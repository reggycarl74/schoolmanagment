class ReportCardsController < ApplicationController
  before_action :require_staff, only: :update_attendance

  def show
    students = current_user.parent? ? accessible_students_with_guardian_permission(:academic_access) : accessible_students
    @student = students.find(params[:id])
    @terms = @student.enrollments.includes(classroom: { academic_year: :terms }).flat_map { |entry| entry.classroom.academic_year.terms }.uniq
    @term = @terms.find { |term| term.id == params[:term_id].to_i } || @terms.max_by(&:chronological_key)
    @classroom = @student.enrollments.includes(:classroom).map(&:classroom)
      .find { |classroom| classroom.academic_year_id == @term&.academic_year_id }
    @promotion_destination = if @classroom
      PromotionItem.joins(:promotion_batch).where(student: @student, promotion_batches: { from_classroom_id: @classroom.id, status: PromotionBatch.statuses[:approved] })
        .order(id: :desc).first&.promotion_batch&.to_classroom&.name
    end
    @report_template = @classroom&.report_template || "classic"
    @grades = grades_for_term
    @subject_results = build_subject_results
    @overall_average = @subject_results.any? ? @subject_results.sum { |result| result[:total_percentage] } / @subject_results.size : 0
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
    accessible_classrooms.where(academic_year_id: term.academic_year_id, id: student.enrollments.select(:classroom_id))
  end

  def grades_for_term
    return Grade.none unless @term

    scope = Grade.joins(assessment: :course_section, enrollment: :student)
      .where(students: { id: @student.id }, course_sections: { term_id: @term.id })
      .includes(assessment: { course_section: :subject })
    current_user.parent? || current_user.student? ? scope.joins(:assessment).where(assessments: { status: :published }) : scope
  end

  def build_subject_results
    results = @grades.group_by { |grade| grade.assessment.course_section.subject }.map do |subject, grades|
      earned = grades.sum { |grade| grade.points.to_d }
      possible = grades.sum { |grade| grade.assessment.maximum_points.to_d }
      percentage = possible.positive? ? earned / possible * 100 : 0
      continuous_grades, exam_grades = grades.partition { |grade| !grade.assessment.exam? }
      continuous_score = normalized_score(continuous_grades, 30)
      exam_score = normalized_score(exam_grades, 70)
      total_percentage = continuous_score + exam_score
      scales = current_school.grading_scales_for(@classroom)
      scale = scales.where("minimum_percentage <= ?", percentage).order(minimum_percentage: :desc).first
      jhs_scale = scales.where("minimum_percentage <= ?", total_percentage).order(minimum_percentage: :desc).first
      class_score_50 = continuous_grades.any? && continuous_grades.all? { |grade| grade.points.present? } ? normalized_score(continuous_grades, 50) : nil
      exam_score_50 = exam_grades.any? && exam_grades.all? { |grade| grade.points.present? } ? normalized_score(exam_grades, 50) : nil
      total_50 = class_score_50 && exam_score_50 ? class_score_50 + exam_score_50 : nil
      { class_score_50:, exam_score_50:, total_50:, subject:, earned:, possible:, percentage:, scale:, continuous_score:, exam_score:, total_percentage:, jhs_scale: }
    end
    classroom = @student.enrollments.find { |enrollment| enrollment.classroom.academic_year_id == @term&.academic_year_id }&.classroom
    positions = classroom&.class_subject_orders&.pluck(:subject_id, :position)&.to_h || {}
    results.sort_by { |result| [ positions.fetch(result[:subject].id, 10_000), result[:subject].position || 10_000, result[:subject].name ] }
  end

  def normalized_score(grades, target)
    possible = grades.sum { |grade| grade.assessment.maximum_points.to_d }
    return 0.to_d unless possible.positive?

    earned = grades.sum { |grade| grade.points.to_d }
    (earned / possible * target).round(1)
  end

  def build_combined_result
    earned = @subject_results.sum { |result| result[:earned] }
    possible = @subject_results.sum { |result| result[:possible] }
    raw_score = possible.positive? ? earned / possible * 100 : 0
    scale = current_school.grading_scales_for(@classroom)
      .where("minimum_percentage <= ?", raw_score).order(minimum_percentage: :desc).first
    { earned:, possible:, raw_score:, grade: scale&.letter || "—", remark: scale&.remark || "Not graded" }
  end
end
