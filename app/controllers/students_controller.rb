class StudentsController < ResourceIndexController
  before_action :require_administrator, only: %i[new create edit update destroy import import_template]
  before_action :load_classrooms, only: %i[index new create edit update]
  before_action :set_student, only: %i[show edit update destroy]

  def index
    @query = params[:q].to_s.strip
    @search_classrooms = accessible_classrooms.includes(:academic_year).order(:name)
    @search_classroom = @search_classrooms.find(params[:classroom_id]) if params[:classroom_id].present?
    scope = accessible_students
    if @search_classroom
      scope = scope.where(id: @search_classroom.enrollments.enrolled.select(:student_id))
    end
    @query.split.each do |word|
      pattern = "%#{ActiveRecord::Base.sanitize_sql_like(word)}%"
      scope = scope.where("students.first_name LIKE :query OR students.last_name LIKE :query OR students.admission_number LIKE :query", query: pattern)
    end
    @records = scope.order(:last_name, :first_name).limit(50)
    respond_to do |format|
      format.html
      format.csv { send_data students_csv, filename: "students-#{Date.current}.csv" }
    end
  end

  def show
    @attendance = @student.enrollments.joins(:attendance_records).group("attendance_records.status").count
  end

  def new
    @student = current_school.students.new(admitted_on: Date.current, status: :active)
  end

  def create
    @student = current_school.students.new(student_params)

    if save_student
      redirect_to students_path, notice: "Student was added successfully."
    else
      render :new, status: :unprocessable_entity
    end
  end

  def edit; end

  def update
    if @student.update(student_params)
      redirect_to @student, notice: "Student profile was updated."
    else
      render :edit, status: :unprocessable_entity
    end
  end

  def destroy
    Student.transaction do
      @student.lock!
      if @student.invoices.exists?
        return redirect_to students_path, alert: "This student has billing records and cannot be deleted. Set their status to Withdrawn instead."
      end
      User.where(student_id: @student.id).find_each { |user| user.update!(active: false, student_id: nil) }
      PromotionItem.where(student_id: @student.id).destroy_all
      @student.enrollments.each(&:destroy!)
      @student.enrollments.reset
      @student.destroy!
    end
    redirect_to students_path, notice: "Student and academic records were deleted. Any linked login was disabled.", status: :see_other
  rescue ActiveRecord::RecordNotDestroyed, ActiveRecord::RecordInvalid, ActiveRecord::InvalidForeignKey
    redirect_to students_path, alert: "This student could not be deleted. No changes were saved.", status: :see_other
  end

  def import_template
    send_data StudentCsvImport.template, filename: "student-import-template.csv", type: "text/csv"
  end

  def import
    classroom = current_school.classrooms.find_by(id: params[:classroom_id]) if params[:classroom_id].present?
    academic_year = current_school.academic_years.find_by(id: params[:academic_year_id]) if params[:academic_year_id].present?
    importer = StudentCsvImport.new(school: current_school, classroom:, academic_year:, file: params[:file])
    imported = importer.call
    breakdown = importer.counts_by_class.sort.map { |name, count| "#{name}: #{count}" }.join(", ")
    redirect_to students_path, notice: "Imported #{imported} students (#{breakdown})."
  rescue StudentCsvImport::Error => error
    redirect_to students_path, alert: "Import failed. No changes were saved. #{error.message}"
  end

  def assessments
    students = current_user.parent? ? accessible_students_with_guardian_permission(:academic_access) : accessible_students
    @student = students.find(params[:id])
    @grades = Grade.joins(:assessment, enrollment: :student)
      .where(enrollments: { student_id: @student.id })
      .includes(:enrollment, assessment: { course_section: %i[classroom subject term] })
      .order("assessments.due_on DESC", "assessments.title")
    @grades = @grades.where(assessments: { status: :published }) if current_user.parent? || current_user.student?
  end

  private

  def set_student
    @student = accessible_students.find(params[:id])
  end

  def student_params
    params.expect(student: %i[admission_number first_name last_name date_of_birth gender admitted_on status medical_notes])
  end

  def save_student
    ActiveRecord::Base.transaction do
      @student.save!
      classroom_id = params.dig(:student, :classroom_id)
      if classroom_id.present?
        classroom = current_school.classrooms.find(classroom_id)
        Enrollment.create!(student: @student, classroom:, enrolled_on: @student.admitted_on)
      end
    end
    true
  rescue ActiveRecord::RecordInvalid, ActiveRecord::RecordNotFound => error
    @student.errors.add(:base, error.message) if @student.errors.empty?
    false
  end

  def load_classrooms
    @classrooms = current_school.classrooms.includes(:academic_year).order(:name)
    @academic_years = current_school.academic_years.order(starts_on: :desc)
  end

  def students_csv
    require "csv"
    CSV.generate(headers: true) do |csv|
      csv << %w[admission_number first_name last_name date_of_birth gender admitted_on status class grade]
      year = current_school.academic_years.find_by(current: true)
      accessible_students.includes(enrollments: { classroom: :grade_level }).find_each do |student|
        enrollment = student.enrollments.select { |entry| entry.enrolled? && entry.classroom.academic_year_id == year&.id }.max_by { |entry| [ entry.enrolled_on || Date.new(1, 1, 1), entry.id ] }
        classroom = enrollment&.classroom
        csv << [ student.admission_number, student.first_name, student.last_name, student.date_of_birth, student.gender, student.admitted_on, student.status, classroom&.name, classroom&.grade_level&.name ]
      end
    end
  end
end
