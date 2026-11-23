require "test_helper"
require "csv"
require "tempfile"

class ResultCsvDownloadsTest < ActionDispatch::IntegrationTest
  setup do
    @classroom = classrooms(:assigned)
    @term = terms(:first)
    @subject = subjects(:math)
    @classroom.update!(result_entry_term: @term)
    @filters = { classroom_id: @classroom.id, subject_id: @subject.id, term_id: @term.id }
    sign_in(users(:admin))
  end

  test "template contains current roster and configured columns with blank scores" do
    component("Practical", 1, 25)
    component("Final Exam", 2, 75, :exam)
    schools(:demo).assessment_components.create!(classroom: @classroom, title: "Inactive", position: 3, maximum_points: 10, kind: :quiz, active: false)
    get new_exam_result_path, params: @filters
    assert_response :success
    assert_select "a[href=?]", template_exam_results_path(@filters)
    get template_exam_results_path, params: @filters
    assert_response :success
    assert_equal "text/csv", response.media_type
    assert_match /attachment/, response.headers["Content-Disposition"]
    table = CSV.parse(response.body, headers: true)
    assert_equal [ "admission_number", "first_name", "last_name", "Practical", "Final Exam" ], table.headers
    assert_equal [ students(:visible).admission_number ], table.map { |row| row["admission_number"] }
    assert_nil table.first["Practical"]
    assert_nil table.first["Final Exam"]
  end

  test "export preserves zero and decimal scores and can be uploaded again" do
    component("Practical", 1, 25)
    component("Final Exam", 2, 75, :exam)
    course = course_sections(:assigned_math)
    enrollment = enrollments(:visible)
    [ [ "Practical", 25, :assignment, 0 ], [ "Final Exam", 75, :exam, 62.5 ] ].each do |title, maximum, kind, points|
      assessment = course.assessments.create!(title: title, maximum_points: maximum, kind: kind, weight: 1, due_on: @term.ends_on)
      assessment.grades.create!(enrollment: enrollment, points: points)
    end
    get export_exam_results_path, params: @filters
    assert_response :success
    exported = response.body
    row = CSV.parse(exported, headers: true).first
    assert_equal "0.0", row["Practical"]
    assert_equal "62.5", row["Final Exam"]
    Tempfile.create([ "results", ".csv" ]) do |file|
      file.write(exported)
      file.flush
      assert_no_difference "Grade.count" do
        post import_exam_results_path, params: @filters.merge(file: Rack::Test::UploadedFile.new(file.path, "text/csv"))
      end
      assert_redirected_to new_exam_result_path(@filters)
      assert_match /Imported results for 1 students/, flash[:notice]
    end
  end

  test "downloads create no course or assessment and exclude withdrawn students" do
    subject = schools(:demo).subjects.create!(name: "New subject", code: "NEW")
    enrollments(:visible).update!(status: :withdrawn)
    assert_no_difference [ "CourseSection.count", "Assessment.count", "Grade.count" ] do
      get export_exam_results_path, params: @filters.merge(subject_id: subject.id)
    end
    assert_response :success
    table = CSV.parse(response.body, headers: true)
    assert_equal 0, table.size
    assert_includes table.headers, "Class Work"
  end

  test "teacher downloads only assigned classes and subjects using the locked term" do
    delete session_path
    sign_in(users(:teacher_user))
    other_term = @classroom.academic_year.terms.create!(name: "Term 2", position: 2)
    get template_exam_results_path, params: @filters.merge(term_id: other_term.id)
    assert_response :success
    assert_match /term-1/, response.headers["Content-Disposition"]
    get export_exam_results_path, params: @filters.merge(classroom_id: classrooms(:unassigned).id)
    assert_response :not_found
    subject = schools(:demo).subjects.create!(name: "Unassigned", code: "UNASSIGNED")
    get template_exam_results_path, params: @filters.merge(subject_id: subject.id)
    assert_response :not_found
    @classroom.update!(result_entry_term: nil)
    get template_exam_results_path, params: @filters
    assert_response :not_found
  end

  test "downloads reject another schools class" do
    other_school = School.create!(name: "Other", code: "OTHER")
    year = other_school.academic_years.create!(name: "2026-2027")
    grade = other_school.grade_levels.create!(name: "Grade 1", position: 1)
    classroom = other_school.classrooms.create!(name: "Other class", academic_year: year, grade_level: grade)
    get export_exam_results_path, params: @filters.merge(classroom_id: classroom.id)
    assert_response :not_found
  end

  private

  def component(title, position, maximum, kind = :assignment)
    schools(:demo).assessment_components.create!(classroom: @classroom, title: title, position: position, maximum_points: maximum, kind: kind, active: true)
  end

  def sign_in(user)
    post session_path, params: { session: { school_code: user.school.code, email: user.email, password: "Password123!" } }
  end
end
