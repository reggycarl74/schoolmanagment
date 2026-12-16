# Uses the active class configuration without rewriting historical assessment marks.
class SubjectResultScore
  def initialize(classroom)
    @classroom = classroom
    @components = classroom.school.assessment_components.where(classroom: classroom, active: true).order(:position).to_a
    @components = classroom.school.assessment_components.where(classroom_id: nil, active: true).order(:position).to_a if @components.empty?
  end

  def filter(scope)
    @components.empty? ? scope : scope.where(assessments: { title: @components.map(&:title) })
  end

  def limits
    return @classroom.jhs_detailed? ? [ 30, 70 ] : [ 50, 50 ] if @components.empty?

    total = @components.sum { |component| component.maximum_points.to_d }
    exam = @components.select { |component| final_exam?(component) }.sum { |component| component.maximum_points.to_d } / total * 100
    [ 100 - exam, exam ]
  end

  def call(grades)
    groups = grades.partition { |grade| !final_exam?(grade.assessment) }
    scores = if @components.empty?
      groups.zip(limits).map do |records, limit|
        next nil if records.empty? || records.any? { |grade| grade.points.nil? }

        possible = records.sum { |grade| grade.assessment.maximum_points.to_d }
        records.sum { |grade| grade.points.to_d } / possible * limit
      end
    else
      indexed = grades.index_by { |grade| grade.assessment.title.downcase }
      total = @components.sum { |component| component.maximum_points.to_d }
      @components.partition { |component| !final_exam?(component) }.map do |components|
        next nil unless components.all? { |component| indexed[component.title.downcase]&.points.present? }

        components.sum do |component|
          grade = indexed.fetch(component.title.downcase)
          grade.points.to_d / grade.assessment.maximum_points.to_d * component.maximum_points.to_d / total * 100
        end
      end
    end
    { continuous: scores[0], exam: scores[1], total: scores.all? ? scores.sum : nil }
  end

  private

  def final_exam?(assessment)
    assessment.exam? && !assessment.title.match?(/mid[\s_-]*term/i)
  end
end
