require "test_helper"
require "csv"

class ResultsOutOf100Test < ActionDispatch::IntegrationTest
  setup do
    @classroom = classrooms(:assigned)
    @course = course_sections(:assigned_math)
    @enrollment = enrollments(:visible)
    @filters = { classroom_id: @classroom.id, subject_id: subjects(:math).id, term_id: terms(:first).id }
    user = users(:admin)
    post session_path, params: { session: { school_code: user.school.code, email: user.email, password: "Password123!" } }
  end

  test "fifty and one hundred fifty point configurations both produce scores out of one hundred" do
    [ 50, 150 ].each do |maximum|
      @classroom.school.assessment_components.where(classroom: @classroom).destroy_all
      @course.assessments.destroy_all
      add_component("EXAM", maximum, :exam, 1, maximum * 0.8)
      scoring = SubjectResultScore.new(@classroom)
      assert_equal 80, scoring.call(@course.assessments.flat_map(&:grades))[:total]
      get new_exam_result_path, params: @filters
      assert_select "th", text: "Total (100)"
      get academic_report_path, params: @filters.merge(format: :csv)
      row = CSV.parse(response.body, headers: true).first
      assert_equal 100, row["possible"].to_d
      assert_equal 80, row["earned"].to_d
    end
  end

  test "mid term contributes to class score and every template uses the configured split" do
    add_component("Class Work", 30, :assignment, 1, 15)
    add_component("Mid Term", 20, :exam, 2, 20)
    add_component("EXAM", 50, :exam, 3, 40)
    grades = @course.assessments.flat_map(&:grades)
    assert_equal({ continuous: 35, exam: 40, total: 75 }, SubjectResultScore.new(@classroom).call(grades))
    Classroom.report_templates.keys.each do |template|
      @classroom.update!(report_template: template)
      get report_card_path(students(:visible), term_id: terms(:first).id)
      assert_response :success
      assert_select "td", text: template == "compact_summary" ? "75%" : "75"
    end
  end

  test "entry and export find older mixed case exams and preserve their saved denominator" do
    add_component("EXAM", 70, :exam, 1, 40, saved_maximum: 50)
    add_component("Class Work", 30, :assignment, 2, 30)
    assessment = @course.assessments.find_by!(title: "EXAM")
    assessment.update!(title: "Exam")
    get new_exam_result_path, params: @filters
    assert_select 'input[name=?][value="40.0"][max="50.0"]', "scores[#{@enrollment.id}][exam]"
    get export_exam_results_path, params: @filters
    assert_equal "40.0", CSV.parse(response.body, headers: true).first["EXAM"]
    post exam_results_path, params: @filters.merge(scores: { @enrollment.id => { exam: "40", class_work: "30" } })
    assert_response :redirect
    assert_equal 50, assessment.reload.maximum_points
    assert_equal 40, assessment.grades.first.points
    assert_equal 86, SubjectResultScore.new(@classroom).call(@course.assessments.flat_map(&:grades))[:total]
  end

  test "combined subjects are averaged out of one hundred and obsolete marks are excluded" do
    add_component("EXAM", 100, :exam, 1, 80)
    other = @classroom.school.subjects.create!(name: "Science", code: "SCI")
    course = @classroom.course_sections.create!(subject: other, term: terms(:first))
    assessment = course.assessments.create!(title: "Exam", maximum_points: 100, kind: :exam, weight: 1)
    assessment.grades.create!(enrollment: @enrollment, points: 60)
    old = @course.assessments.create!(title: "Obsolete Exam", maximum_points: 50, kind: :exam, weight: 1)
    old.grades.create!(enrollment: @enrollment, points: 50)
    get academic_report_path, params: @filters.except(:subject_id).merge(format: :csv)
    row = CSV.parse(response.body, headers: true).first
    assert_equal 70, row["earned"].to_d
    assert_equal 100, row["possible"].to_d
    assert_equal 50, old.grades.first.points
  end

  test "missing configured marks do not become a completed perfect result" do
    add_component("Class Work", 30, :assignment, 1, 30)
    component = @classroom.school.assessment_components.create!(classroom: @classroom, title: "EXAM", maximum_points: 70, kind: :exam, position: 2)
    assert_nil SubjectResultScore.new(@classroom).call(@course.assessments.flat_map(&:grades))[:total]
    assert component.persisted?
  end

  private

  def add_component(title, maximum, kind, position, points, saved_maximum: maximum)
    @classroom.school.assessment_components.create!(classroom: @classroom, title: title, maximum_points: maximum, kind: kind, position: position)
    assessment = @course.assessments.create!(title: title, maximum_points: saved_maximum, kind: kind, weight: 1)
    assessment.grades.create!(enrollment: @enrollment, points: points)
  end
end
