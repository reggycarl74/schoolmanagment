class ClassAssessmentSettingsCopy
  class Error < StandardError; end

  def self.call(school:, source:, target:, selection:)
    raise Error, "Choose a different source class." if source == target
    raise Error, "Both classes must belong to this school." unless [ source.school_id, target.school_id ].all? { |id| id == school.id }
    raise Error, "Choose columns, grade bands, or both." unless %w[components scales both].include?(selection)
    Classroom.transaction do
      target.lock!
      if %w[components both].include?(selection)
        records = school.assessment_components.where(classroom: source).order(:position)
        records = school.assessment_components.where(classroom_id: nil).order(:position) unless records.where(active: true).exists?
        attributes = if records.where(active: true).exists?
          records.map { |r| r.attributes.slice("title", "maximum_points", "kind", "position", "active") }
        else
          ExamResultsController::DEFAULT_COMPONENTS.values.each_with_index.map { |d, i| d.merge(position: i + 1, active: true) }
        end
        school.assessment_components.where(classroom: target).destroy_all
        attributes.each { |a| school.assessment_components.create!(a.merge(classroom: target)) }
      end
      if %w[scales both].include?(selection)
        attributes = school.grading_scales_for(source).map { |r| r.attributes.slice("letter", "minimum_percentage", "remark") }
        raise Error, "Source class has no grade bands. Configure them first." if attributes.empty?
        school.grading_scales.where(classroom: target).destroy_all
        attributes.each { |a| school.grading_scales.create!(a.merge(classroom: target)) }
      end
    end
  end
end
