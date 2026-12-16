class AssessmentSettingsController < ApplicationController
  before_action :require_administrator

  def show
    @report_years = current_school.academic_years.includes(:terms).order(current: :desc, name: :desc)
    @classrooms = current_school.classrooms.includes(academic_year: :terms).order(:name)
    @classroom = current_school.classrooms.find_by(id: params[:classroom_id])
    @components = current_school.assessment_components.where(classroom: @classroom).order(:position)
    @scales = current_school.grading_scales.where(classroom: @classroom).order(minimum_percentage: :desc)
    @using_default_scales = @classroom.present? && @scales.empty?
    @subjects = current_school.subjects.order(:name)
    @subject_positions = @classroom ? @classroom.class_subject_orders.index_by(&:subject_id) : {}
  end

  def apply_report_view_term
    selection = params[:report_view_selection].to_s
    if (match = /\Aterm:(\d+)\z/.match(selection))
      term = Term.joins(:academic_year).where(academic_years: { school_id: current_school.id }).find(match[1])
      year = term.academic_year
    elsif (match = /\Ayear:(\d+)\z/.match(selection))
      year = current_school.academic_years.find(match[1])
      term = nil
    else
      return redirect_to assessment_settings_path, alert: "Choose a report term or unlock an academic year."
    end

    count = 0
    Classroom.transaction do
      current_school.classrooms.where(academic_year: year).lock.each do |classroom|
        classroom.update!(report_view_term: term)
        count += 1
      end
    end
    message = term ? "Teacher report viewing locked to #{term.name}" : "Teacher report viewing unlocked"
    redirect_to assessment_settings_path, notice: "#{message} for all #{count} classes in #{year.name}.", status: :see_other
  rescue ActiveRecord::RecordInvalid => error
    redirect_to assessment_settings_path, alert: "No classes were changed. #{error.record.errors.full_messages.to_sentence}", status: :see_other
  end

  def copy_from_class
    target = current_school.classrooms.find(params[:classroom_id])
    source = current_school.classrooms.find(params[:source_classroom_id])
    ClassAssessmentSettingsCopy.call(school: current_school, source: source, target: target, selection: params[:selection])
    redirect_to assessment_settings_path(classroom_id: target.id), notice: "Settings copied from #{source.name}. Each class can now be edited independently."
  rescue ClassAssessmentSettingsCopy::Error, ActiveRecord::RecordInvalid => error
    redirect_to assessment_settings_path(classroom_id: target.id), alert: error.message
  end

  def create
    if params[:setting_type] == "classroom"
      return save_classroom_configuration
    end

    record = if params[:setting_type] == "scale"
      classroom = current_school.classrooms.find_by(id: params.dig(:grading_scale, :classroom_id))
      current_school.grading_scales.new(params.expect(grading_scale: %i[letter minimum_percentage remark]).merge(classroom:))
    else
      classroom = current_school.classrooms.find_by(id: params.dig(:assessment_component, :classroom_id))
      current_school.assessment_components.new(params.expect(assessment_component: %i[classroom_id title maximum_points kind position active]).merge(classroom: classroom))
    end
    record.save!
    redirect_to assessment_settings_path(classroom_id: record.try(:classroom_id)), notice: "Assessment setting was added."
  rescue ActiveRecord::RecordInvalid => error
    redirect_to assessment_settings_path(classroom_id: error.record.try(:classroom_id)), alert: error.record.errors.full_messages.to_sentence
  end

  def update_component
    component = current_school.assessment_components.find(params[:id])
    component.update!(component_params)
    redirect_to assessment_settings_path(classroom_id: component.classroom_id), notice: "Assessment component was updated."
  rescue ActiveRecord::RecordInvalid => error
    redirect_to assessment_settings_path(classroom_id: error.record.classroom_id), alert: error.record.errors.full_messages.to_sentence
  end

  def destroy_component
    component = current_school.assessment_components.find(params[:id])
    classroom_id = component.classroom_id
    component.destroy!
    redirect_to assessment_settings_path(classroom_id: classroom_id), notice: "Assessment component was removed."
  end

  def edit_scale
    @scale = current_school.grading_scales.find(params[:id])
  end

  def update_scale
    @scale = current_school.grading_scales.find(params[:id])
    if @scale.update(params.expect(grading_scale: %i[letter minimum_percentage remark]))
      redirect_to assessment_settings_path(classroom_id: @scale.classroom_id), notice: "Grade band was updated."
    else
      render :edit_scale, status: :unprocessable_entity
    end
  end

  def destroy_scale
    scale = current_school.grading_scales.find(params[:id])
    classroom_id = scale.classroom_id
    scale.destroy!
    redirect_to assessment_settings_path(classroom_id:), notice: "Grade band was removed."
  end

  private

  def component_params
    params.expect(assessment_component: %i[title maximum_points kind position active])
  end

  def save_classroom_configuration
    classroom = current_school.classrooms.find(params[:classroom_id])
    term = params[:result_entry_term_id].present? ? classroom.academic_year.terms.find(params[:result_entry_term_id]) : nil
    view_term = if params.key?(:report_view_term_id)
      params[:report_view_term_id].present? ? classroom.academic_year.terms.find(params[:report_view_term_id]) : nil
    else
      classroom.report_view_term
    end
    positions = params.fetch(:subject_positions, {}).permit!.to_h
    report_template = params[:report_template].presence || classroom.report_template
    unless Classroom.report_templates.key?(report_template)
      return redirect_to assessment_settings_path(classroom_id: classroom.id), alert: "Choose a valid report template."
    end

    ActiveRecord::Base.transaction do
      classroom.update!(result_entry_term: term, report_template: report_template, report_view_term: view_term)
      classroom.class_subject_orders.destroy_all
      positions.filter_map { |subject_id, position| [ subject_id, position ] if position.present? }.each do |subject_id, position|
        classroom.class_subject_orders.create!(subject: current_school.subjects.find(subject_id), position: position)
      end
    end
    redirect_to assessment_settings_path(classroom_id: classroom.id), notice: "Class assessment workflow was updated."
  end
end
