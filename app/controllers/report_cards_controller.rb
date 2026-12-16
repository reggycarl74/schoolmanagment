class ReportCardsController < ApplicationController
  before_action :require_staff, only: :update_attendance

  def show
    students = current_user.parent? ? accessible_students_with_guardian_permission(:academic_access) : accessible_students
    @student = students.find(params[:id])
    report_enrollments = @student.enrollments
    if current_user.teacher?
      report_enrollments = report_enrollments.enrolled.where(classroom_id: accessible_classrooms.select(:id))
    end
    report_classrooms = report_enrollments.includes(classroom: { academic_year: :terms }).map(&:classroom)
    @terms = report_classrooms.flat_map do |classroom|
      if current_user.teacher? && classroom.report_view_term_id.present?
        classroom.academic_year.terms.where(id: classroom.report_view_term_id).to_a
      else
        classroom.academic_year.terms.to_a
      end
    end.uniq
    if current_user.teacher? && params[:term_id].present? && @terms.none? { |term| term.id == params[:term_id].to_i }
      return redirect_to report_card_path(@student), alert: "This report term is locked by the administrator."
    end
    preferred_classroom = report_classrooms.select { |classroom| classroom.academic_year.current? }.max_by(&:id) || report_classrooms.max_by(&:id)
    preferred_term_id = preferred_classroom&.report_view_term_id || preferred_classroom&.result_entry_term_id
    @term = @terms.find { |term| term.id == params[:term_id].to_i } ||
      @terms.find { |term| term.id == preferred_term_id } || @terms.max_by(&:chronological_key)
    @classroom = report_classrooms
      .find { |classroom| classroom.academic_year_id == @term&.academic_year_id }
    @report_view_locked = current_user.teacher? && @classroom&.report_view_term_id.present?
    @promotion_destination = if @classroom
      PromotionItem.joins(:promotion_batch).where(student: @student, promotion_batches: { from_classroom_id: @classroom.id, status: PromotionBatch.statuses[:approved] })
        .order(id: :desc).first&.promotion_batch&.to_classroom&.name
    end
    @report_template = @classroom&.report_template || "classic"
    @result_scoring = SubjectResultScore.new(@classroom) if @classroom
    @class_score_limit, @exam_score_limit = @result_scoring&.limits || [ 50, 50 ]
    @grades = grades_for_term
    @subject_results = build_subject_results
    completed_scores = @subject_results.filter_map { |result| result[:total_percentage] }
    @overall_average = completed_scores.any? ? completed_scores.sum / completed_scores.size : 0
    @combined_result = build_combined_result
    @comments = @term ? @student.report_card_comments.where(term: @term).includes(:author).order(:kind) : ReportCardComment.none
    @comments = @comments.where(approved: true) if current_user.parent? || current_user.student?
    @remark_templates = current_school.report_card_remark_templates.available
    @comment_kinds = ReportCardComment.kinds.keys
    @comment_kinds -= [ "administrator" ] unless current_user.administrator?
    @remark_templates = @remark_templates.where(kind: @comment_kinds)
    @report_attendance = @term && @student.report_attendances.find_by(term: @term)
    @can_edit_attendance = @term && (current_user.administrator? || current_user.teacher?) && attendance_classrooms(@student, @term).exists?
    enrollment_ids = @student.enrollments.pluck(:id)
    @attendance = if @term&.dates_configured?
      AttendanceRecord.where(enrollment_id: enrollment_ids, attendance_date: @term.starts_on..@term.ends_on).group(:status).count
    else
      {}
    end
    @attendance_present = @report_attendance&.days_present || (@attendance.any? ? @attendance.fetch("present", 0) + @attendance.fetch("late", 0) : nil)
    @attendance_possible = @report_attendance&.days_possible || (@attendance.any? ? @attendance.values.sum : nil)
  end

  def update_attendance
    return redirect_to(root_path, alert: "Only teachers and administrators can edit report attendance.") unless current_user.administrator? || current_user.teacher?

    student = accessible_students.find(params[:id])
    term = Term.joins(:academic_year).where(academic_years: { school_id: current_school.id }).find(params[:term_id])
    raise ActiveRecord::RecordNotFound unless attendance_classrooms(student, term).exists?

    record = student.report_attendances.find_or_initialize_by(term: term)
    values = params.expect(report_attendance: %i[days_present days_possible])
    if values.values_at(:days_present, :days_possible).all?(&:blank?)
      record.destroy! if record.persisted?
    else
      record.update!(values)
    end
    redirect_to report_card_path(student, term_id: term.id), notice: "Report attendance was saved.", status: :see_other
  rescue ActiveRecord::RecordInvalid => error
    redirect_to report_card_path(student, term_id: term.id), alert: error.record.errors.full_messages.to_sentence, status: :see_other
  end

  private

  def attendance_classrooms(student, term)
    scope = accessible_classrooms.where(academic_year_id: term.academic_year_id, id: student.enrollments.select(:classroom_id))
    scope = scope.where(report_view_term_id: [ nil, term.id ]) if current_user.teacher?
    scope
  end

  def grades_for_term
    return Grade.none unless @term

    scope = Grade.joins(assessment: :course_section, enrollment: :student)
      .where(students: { id: @student.id }, course_sections: { term_id: @term.id })
      .includes(assessment: { course_section: :subject })
    scope = @result_scoring.filter(scope) if @result_scoring
    current_user.parent? || current_user.student? ? scope.joins(:assessment).where(assessments: { status: :published }) : scope
  end

  def build_subject_results
    results = @grades.group_by { |grade| grade.assessment.course_section.subject }.map do |subject, grades|
      scores = @result_scoring.call(grades)
      percentage = scores[:total]
      scale = percentage && current_school.grading_scales_for(@classroom)
        .where("minimum_percentage <= ?", percentage).order(minimum_percentage: :desc).first
      { subject:, earned: percentage, possible: 100, percentage:, scale:,
        class_score_50: scores[:continuous], exam_score_50: scores[:exam], total_50: percentage,
        continuous_score: scores[:continuous], exam_score: scores[:exam], total_percentage: percentage, jhs_scale: scale }
    end
    classroom = @student.enrollments.find { |enrollment| enrollment.classroom.academic_year_id == @term&.academic_year_id }&.classroom
    positions = classroom&.class_subject_orders&.pluck(:subject_id, :position)&.to_h || {}
    results.sort_by { |result| [ positions.fetch(result[:subject].id, 10_000), result[:subject].position || 10_000, result[:subject].name ] }
  end

  def build_combined_result
    completed = @subject_results.filter_map { |result| result[:percentage] }
    raw_score = completed.any? ? completed.sum / completed.size : 0
    earned = raw_score
    possible = 100
    scale = current_school.grading_scales_for(@classroom)
      .where("minimum_percentage <= ?", raw_score).order(minimum_percentage: :desc).first
    { earned:, possible:, raw_score:, grade: scale&.letter || "—", remark: scale&.remark || "Not graded" }
  end
end
