require "csv"
require "securerandom"

class StudentCsvImport
  class Error < StandardError; end

  REQUIRED_HEADERS = %w[first_name last_name].freeze
  HEADERS = (REQUIRED_HEADERS + %w[admission_number date_of_birth gender admitted_on class grade status medical_notes enrolled_on]).freeze
  UPDATABLE = %w[first_name last_name date_of_birth gender admitted_on status medical_notes].freeze
  MAX_BYTES = 2.megabytes

  def self.template
    CSV.generate { |csv| csv << HEADERS }
  end

  attr_reader :counts_by_class

  # classroom: optional default class for rows whose "class" column is blank.
  # academic_year: the year whose classes the "class" column is matched against;
  # defaults to the default class's year, then the school's current year.
  def initialize(school:, file:, classroom: nil, academic_year: nil)
    @school, @classroom, @file = school, classroom, file
    @academic_year = academic_year || classroom&.academic_year || school.academic_years.find_by(current: true)
    @counts_by_class = Hash.new(0)
  end

  def call
    raise Error, "Select a CSV file." unless @file.respond_to?(:read)
    raise Error, "Select a class belonging to your school." if @classroom && @classroom.school_id != @school.id
    raise Error, "Select an academic year belonging to your school." if @academic_year && @academic_year.school_id != @school.id
    raise Error, "The default class must belong to the selected academic year." if @classroom && @academic_year && @classroom.academic_year_id != @academic_year.id
    text = @file.read(MAX_BYTES + 1).to_s
    raise Error, "The CSV must be smaller than 2 MB." if text.bytesize > MAX_BYTES
    text = text.dup.force_encoding(Encoding::UTF_8).delete_prefix("\uFEFF")
    raise Error, "Save the CSV with UTF-8 encoding." unless text.valid_encoding?
    table = CSV.parse(text, headers: true, skip_blanks: true)
    headers = table.headers.map { |header| header&.strip&.downcase }
    missing = REQUIRED_HEADERS - headers
    raise Error, "Missing columns: #{missing.join(', ')}." if missing.any?
    raise Error, "Column names must be unique and cannot be blank." if headers.any?(&:blank?) || headers.uniq != headers
    unknown = headers - HEADERS
    raise Error, "Unknown columns: #{unknown.join(', ')}. Use the downloadable template." if unknown.any?
    raise Error, "Add a class or grade column to the CSV or select a default class." if @classroom.nil? && (headers & %w[class grade]).empty?
    raise Error, "No current academic year is set. Select an academic year or class." if @academic_year.nil?
    count = 0
    seen = {}
    reserved_numbers = table.map { |row| row.fields[headers.index("admission_number")]&.strip&.downcase }.compact if headers.include?("admission_number")
    Student.transaction(requires_new: true) do
      table.each_with_index do |row, index|
        next if row.fields.all?(&:blank?)
        begin
          raise Error, "Too many values in this row." if row.fields.length > headers.length
          values = headers.zip(row.fields).to_h.transform_values { |value| value&.strip }
          generated = values["admission_number"].blank?
          number = values["admission_number"].presence || generate_admission_number(seen, reserved_numbers || [])
          raise Error, "Duplicate admission_number #{number}." if seen[number.downcase]
          seen[number.downcase] = true
          %w[date_of_birth admitted_on enrolled_on].each do |key|
            next if values[key].blank?
            raise Error, "#{key} must be a valid date in YYYY-MM-DD format." unless values[key].match?(/\A\d{4}-\d{2}-\d{2}\z/)
            begin
              values[key] = Date.iso8601(values[key])
            rescue Date::Error
              raise Error, "#{key} must be a valid date in YYYY-MM-DD format."
            end
          end
          { "gender" => Student.genders, "status" => Student.statuses }.each do |key, choices|
            next if values[key].blank?
            values[key] = values[key].downcase
            raise Error, "#{key} must be one of: #{choices.keys.join(', ')}." unless choices.key?(values[key])
          end
          classroom = resolve_classroom(values["class"], values["grade"])
          student = generated ? @school.students.new(admission_number: number) : @school.students.find_or_initialize_by(admission_number: number)
          conflict = student.enrollments.joins(:classroom).where(classrooms: { academic_year_id: classroom.academic_year_id }).where.not(classroom_id: classroom.id).where(status: :enrolled).exists?
          raise Error, "#{number} is already enrolled in another class for this academic year. Transfer the student separately." if conflict
          # Blank cells never overwrite existing details; new students get safe defaults.
          student.assign_attributes(values.slice(*UPDATABLE).compact_blank)
          if student.new_record?
            %w[first_name last_name].each { |key| raise Error, "#{key} is required for new student #{number}." if values[key].blank? }
            student.gender ||= "undisclosed"
            student.admitted_on ||= values["enrolled_on"].presence || Date.current
          end
          student.save!
          enrollment = student.enrollments.find_or_initialize_by(classroom:)
          if enrollment.new_record?
            enrollment.enrolled_on = values["enrolled_on"].presence || student.admitted_on
            enrollment.save!
          end
          count += 1
          @counts_by_class[classroom.name] += 1
        rescue Error, ActiveRecord::RecordInvalid => error
          raise Error, "Row #{index + 2}: #{error.message}"
        end
      end
      raise Error, "The CSV contains no students." if count.zero?
    end
    count
  rescue CSV::MalformedCSVError
    raise Error, "The file is not a valid CSV. Check its quoting and save it as CSV UTF-8."
  rescue ActiveRecord::RecordNotUnique
    raise Error, "An admission number or enrollment already exists. Check for duplicates and retry."
  end

  private

  def generate_admission_number(seen, reserved_numbers)
    loop do
      number = "STU-#{SecureRandom.hex(8).upcase}"
      next if seen.key?(number.downcase) || reserved_numbers.include?(number.downcase)
      return number unless @school.students.exists?(admission_number: number)
    end
  end

  def resolve_classroom(name, grade)
    classrooms = (@available_classrooms ||= @school.classrooms.where(academic_year: @academic_year).includes(:grade_level).to_a)
    if name.present?
      classroom = classrooms.find { |record| normalize(record.name) == normalize(name) }
      raise Error, "Class \"#{name}\" does not exist in #{@academic_year.name}. Use the exact class name." unless classroom
    elsif grade.present?
      matches = classrooms.select { |record| normalize(record.grade_level.name) == normalize(grade) }
      classroom = matches.include?(@classroom) ? @classroom : (matches.one? ? matches.first : nil)
      if classroom.nil?
        raise Error, "Grade \"#{grade}\" has no class in #{@academic_year.name}." if matches.empty?
        raise Error, "Grade \"#{grade}\" has multiple classes. Fill in class (#{matches.map(&:name).join(', ')}) or select a matching default class."
      end
    else
      classroom = @classroom || raise(Error, "class or grade is required.")
    end
    if grade.present? && normalize(classroom.grade_level.name) != normalize(grade)
      raise Error, "Grade \"#{grade}\" does not match class \"#{classroom.name}\" (#{classroom.grade_level.name})."
    end
    classroom
  end

  def normalize(name) = name.to_s.squish.downcase
end
