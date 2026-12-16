class ExamResultsController < ApplicationController
  before_action :require_staff
  DEFAULT_COMPONENTS = {
    class_work: { title: "Class Work", maximum_points: 10, kind: :assignment },
    class_test: { title: "Class Test", maximum_points: 10, kind: :quiz },
    project: { title: "Project", maximum_points: 10, kind: :project },
    mid_term: { title: "Mid Term", maximum_points: 20, kind: :exam },
    exam: { title: "Exam", maximum_points: 50, kind: :exam }
  }.freeze

  before_action :load_options

  def index
    redirect_to new_exam_result_path
  end

  def new
    required = filter_params.values_at(:classroom_id, :subject_id)
    load_grid if required.all?(&:present?) && (current_user.teacher? || filter_params[:term_id].present?)
  rescue ActiveRecord::RecordNotFound => error
    @course = nil
    @form_error = error.message.start_with?("You are not assigned") ? error.message : "Choose a class, subject, and term from the same academic year."
  end

  def create
    load_selected_records

    ActiveRecord::Base.transaction do
      assessments = build_assessments

      score_params.each do |enrollment_id, scores|
        enrollment = @classroom.enrollments.find(enrollment_id)

        @components.each_key do |component|
          points = scores[component.to_s]
          next if points.blank?

          grade = assessments.fetch(component).grades.find_or_initialize_by(enrollment:)
          grade.assign_attributes(points:, graded_at: Time.current, graded_by: current_user)
          grade.save!
        end
      end
    end

    redirect_to new_exam_result_path(filter_params), notice: "Exam results were saved successfully."
  rescue ActiveRecord::RecordInvalid, ActiveRecord::RecordNotFound => error
    @form_error = error.message
    begin
      load_grid
      score_params.each do |enrollment_id, scores|
        @components.each do |key, definition|
          @saved_scores[[ enrollment_id.to_i, @assessment_ids[definition[:title]] || key ]] = scores[key.to_s] if scores.key?(key.to_s)
        end
      end
    rescue ActiveRecord::RecordNotFound
      @course = nil
    end
    render :new, status: :unprocessable_entity
  end

  def import
    load_selected_records
    imported = ResultSpreadsheetImport.new(file: params[:file], classroom: @classroom, course: @course, term: @term, components: @components, graded_by: current_user).call
    redirect_to new_exam_result_path(filter_params), notice: "Imported results for #{imported} students."
  rescue ResultSpreadsheetImport::Error, ActiveRecord::RecordNotFound => error
    redirect_to new_exam_result_path(filter_params), alert: "Result upload failed. No scores were changed. #{error.message}"
  end

  def export
    download_csv(template: false)
  end

  def template
    download_csv(template: true)
  end

  private

  def download_csv(template:)
    load_selected_records(create_course: false)
    csv = ResultCsvExport.new(classroom: @classroom, course: @course, components: @components).call(template: template)
    filename = [ @classroom.name, @classroom.academic_year.name, @term.name, @subject.name, template ? "template" : "results" ].map { |part| part.parameterize }.join("-")
    send_data csv, filename: "#{filename}.csv", type: "text/csv; charset=utf-8", disposition: "attachment"
  end

  def filter_params
    params.permit(:classroom_id, :subject_id, :term_id)
  end

  def score_params
    params.fetch(:scores, {}).permit!.to_h
  end

  def load_selected_records(create_course: true)
    @classroom = accessible_classrooms.find(filter_params[:classroom_id])
    @subject = current_school.subjects.find(filter_params[:subject_id])
    requested_term_id = current_user.teacher? ? @classroom.result_entry_term_id : filter_params[:term_id]
    raise ActiveRecord::RecordNotFound if requested_term_id.blank?

    @term = @classroom.academic_year.terms.find(requested_term_id)
    if current_user.teacher? && !TeachingAssignment.exists?(teacher: current_user.teacher, classroom: @classroom, subject: @subject)
      raise ActiveRecord::RecordNotFound, "You are not assigned to this class and subject."
    end
    scope = { classroom: @classroom, subject: @subject, term: @term }
    @course = create_course ? CourseSection.find_or_create_by!(scope) : CourseSection.find_by(scope)
    @components = component_definitions(@classroom).transform_values(&:dup)
    configured_total = @components.values.sum { |definition| definition[:maximum_points].to_d }
    existing = @course ? @course.assessments.where(title: @components.values.pluck(:title)).index_by { |assessment| assessment.title.downcase } : {}
    @components.each_value do |definition|
      definition[:contribution] = definition[:maximum_points].to_d / configured_total * 100
      assessment = existing[definition[:title].downcase]
      # Keep the original denominator for marks already entered; normalize for viewing.
      definition[:maximum_points] = assessment.maximum_points if assessment&.grades&.exists?
    end
  end

  def load_grid
    load_selected_records
    @enrollments = @classroom.enrollments.includes(:student).where(status: :enrolled).sort_by { |record| record.student.full_name }
    assessments = @course.assessments.where(title: @components.values.pluck(:title)).index_by { |assessment| assessment.title.downcase }
    @saved_scores = Grade.where(assessment: assessments.values, enrollment: @enrollments)
      .pluck(:enrollment_id, :assessment_id, :points)
      .to_h { |enrollment_id, assessment_id, points| [ [ enrollment_id, assessment_id ], points ] }
    @assessment_ids = @components.values.to_h { |definition| [ definition[:title], assessments[definition[:title].downcase]&.id ] }
  end

  def build_assessments
    @components.to_h do |key, definition|
      assessment = @course.assessments.find_or_initialize_by(title: definition[:title])
      assessment.assign_attributes(
        maximum_points: definition[:maximum_points],
        kind: definition[:kind],
        weight: 1,
        due_on: @term.ends_on || assessment.due_on
      )
      assessment.save!
      [ key, assessment ]
    end
  end

  def load_options
    @components = DEFAULT_COMPONENTS
    @classrooms = accessible_classrooms.includes(:academic_year).order(:name)
    @subjects = current_school.subjects.order(:name)
    @terms = current_school.academic_years.includes(:terms).flat_map(&:terms).sort_by(&:chronological_key).reverse
  end

  def component_definitions(classroom)
    records = current_school.assessment_components.where(classroom: classroom, active: true).order(:position)
    records = current_school.assessment_components.where(classroom_id: nil, active: true).order(:position) if records.empty?
    return DEFAULT_COMPONENTS if records.empty?

    records.to_h do |record|
      [ record.title.parameterize(separator: "_").to_sym, { title: record.title, maximum_points: record.maximum_points, kind: record.kind } ]
    end
  end
end
