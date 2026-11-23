require "csv"

# Imports reusable teacher remarks (the report-card remark library) from a CSV.
# Rows are matched by title: existing remarks are updated, new ones created.
# The import is all-or-nothing.
class RemarkTemplateCsvImport
  class Error < StandardError; end

  REQUIRED_HEADERS = %w[title remark].freeze
  HEADERS = (REQUIRED_HEADERS + %w[category available]).freeze
  MAX_BYTES = 2.megabytes
  TRUE_VALUES = %w[yes y true 1].freeze
  FALSE_VALUES = %w[no n false 0].freeze

  SAMPLE_ROWS = [
    [ "Excellent performance", "An excellent performance this term. Keep up the hard work and dedication.", "homeroom_teacher", "yes" ],
    [ "Good progress", "Has made good progress this term and shows a positive attitude to learning.", "homeroom_teacher", "yes" ],
    [ "Can do better", "Capable of doing better with more effort and concentration in class.", "homeroom_teacher", "yes" ],
    [ "Needs improvement", "Needs to improve and should pay more attention to homework and class exercises.", "homeroom_teacher", "yes" ],
    [ "Strong in subject", "Shows a strong understanding of this subject. Well done.", "subject_teacher", "yes" ],
    [ "Well behaved", "Well behaved, respectful and cooperates well with others.", "conduct", "yes" ],
    [ "Promoted", "Promoted to the next class. Congratulations.", "administrator", "yes" ]
  ].freeze

  def self.template
    CSV.generate do |csv|
      csv << HEADERS
      SAMPLE_ROWS.each { |row| csv << row }
    end
  end

  def initialize(school:, author:, file:)
    @school, @author, @file = school, author, file
  end

  def call
    raise Error, "Select a CSV file." unless @file.respond_to?(:read)
    text = @file.read(MAX_BYTES + 1).to_s
    raise Error, "The CSV must be smaller than 2 MB." if text.bytesize > MAX_BYTES
    text = text.dup.force_encoding(Encoding::UTF_8).delete_prefix("﻿")
    raise Error, "Save the CSV with UTF-8 encoding." unless text.valid_encoding?

    table = CSV.parse(text, headers: true, skip_blanks: true)
    headers = table.headers.map { |header| header&.strip&.downcase }
    missing = REQUIRED_HEADERS - headers
    raise Error, "Missing columns: #{missing.join(', ')}." if missing.any?
    raise Error, "Column names must be unique and cannot be blank." if headers.any?(&:blank?) || headers.uniq != headers
    unknown = headers - HEADERS
    raise Error, "Unknown columns: #{unknown.join(', ')}. Use the sample CSV." if unknown.any?

    created = updated = 0
    seen = {}
    ReportCardRemarkTemplate.transaction(requires_new: true) do
      table.each_with_index do |row, index|
        next if row.fields.all?(&:blank?)
        begin
          raise Error, "Too many values in this row." if row.fields.length > headers.length
          values = headers.zip(row.fields).to_h.transform_values { |value| value&.strip }
          title = values["title"].to_s.squish
          raise Error, "title is required." if title.blank?
          raise Error, "remark is required." if values["remark"].blank?
          raise Error, "Duplicate title \"#{title}\"." if seen[title.downcase]
          seen[title.downcase] = true

          template = @school.report_card_remark_templates.where("LOWER(title) = ?", title.downcase).first ||
            @school.report_card_remark_templates.new(title:, author: @author)
          template.body = values["remark"]
          template.kind = category(values["category"]) if values["category"].present? || template.new_record?
          template.active = available(values["available"]) if values["available"].present? || template.new_record?
          template.new_record? ? created += 1 : updated += 1
          template.save!
        rescue Error, ActiveRecord::RecordInvalid => error
          raise Error, "Row #{index + 2}: #{error.message}"
        end
      end
      raise Error, "The CSV contains no remarks." if (created + updated).zero?
    end
    { created:, updated: }
  rescue CSV::MalformedCSVError
    raise Error, "The file is not a valid CSV. Check its quoting and save it as CSV UTF-8."
  end

  private

  def category(value)
    return "homeroom_teacher" if value.blank?

    key = value.downcase.strip.tr(" -", "__")
    key = "homeroom_teacher" if %w[class_teacher homeroom].include?(key)
    key = "subject_teacher" if key == "subject"
    raise Error, "category must be one of: #{ReportCardRemarkTemplate.kinds.keys.join(', ')}." unless ReportCardRemarkTemplate.kinds.key?(key)
    key
  end

  def available(value)
    return true if value.blank?

    normalized = value.downcase
    return true if TRUE_VALUES.include?(normalized)
    return false if FALSE_VALUES.include?(normalized)
    raise Error, "available must be yes or no."
  end
end
