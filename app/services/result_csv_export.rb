require "csv"

class ResultCsvExport
  def initialize(classroom:, course:, components:)
    @classroom, @course, @components = classroom, course, components
  end

  def call(template: false)
    enrollments = @classroom.enrollments.enrolled.includes(:student).sort_by { |enrollment| [ enrollment.student.full_name, enrollment.id ] }
    titles = @components.values.pluck(:title)
    assessments = @course && !template ? @course.assessments.where(title: titles).index_by { |assessment| assessment.title.downcase } : {}
    scores = Grade.where(assessment: assessments.values, enrollment: enrollments)
      .pluck(:enrollment_id, :assessment_id, :points)
      .to_h { |enrollment_id, assessment_id, points| [ [ enrollment_id, assessment_id ], points ] }
    CSV.generate do |csv|
      csv << [ "admission_number", "first_name", "last_name", *titles ]
      enrollments.each do |enrollment|
        student = enrollment.student
        values = titles.map do |title|
          score = scores[[ enrollment.id, assessments[title.downcase]&.id ]]
          score&.to_s("F")
        end
        csv << [ student.admission_number, spreadsheet_text(student.first_name), spreadsheet_text(student.last_name), *values ]
      end
    end
  end

  private

  def spreadsheet_text(value)
    value.match?(/\A[=+@\-\t\r\n]/) ? "'#{value}" : value
  end
end
