require "test_helper"
require "tempfile"

class UndatedResultEntryTest < ActionDispatch::IntegrationTest
  setup do
    @term = terms(:first)
    @term.update!(starts_on: nil, ends_on: nil)
    classrooms(:assigned).update!(result_entry_term: @term)
    user = users(:teacher_user)
    post session_path, params: { session: { school_code: user.school.code, email: user.email, password: "Password123!" } }
    @filters = { classroom_id: classrooms(:assigned).id, subject_id: subjects(:math).id }
  end

  test "teacher saves zero and decimal scores with no term dates" do
    post exam_results_path, params: @filters.merge(scores: { enrollments(:visible).id.to_s => { class_work: "0", exam: "42.5" } })
    assert_response :redirect
    grades = Grade.where(enrollment: enrollments(:visible)).joins(:assessment)
    assert_equal 2, grades.count
    assert_equal 42.5, grades.find_by!(assessments: { title: "Exam" }).points
    assert_equal 0, grades.find_by!(assessments: { title: "Class Work" }).points
    assert_equal users(:teacher_user).id, grades.first.graded_by_id
    assert_nil grades.first.assessment.due_on
    get assessments_student_path(students(:visible))
    assert_response :success
  end

  test "invalid manual scores remain visible and save no partial marks" do
    assert_no_difference [ "Assessment.count", "Grade.count" ] do
      post exam_results_path, params: @filters.merge(scores: { enrollments(:visible).id.to_s => { class_work: "8", exam: "51" } })
    end
    assert_response :unprocessable_entity
    assert_select "input[name=?][value='8']", "scores[#{enrollments(:visible).id}][class_work]"
    assert_select "input[name=?][value='51']", "scores[#{enrollments(:visible).id}][exam]"
  end

  test "CSV works without dates and invalid CSV rolls back assessment creation" do
    upload("8", "42")
    assert_response :redirect
    assert_match /Imported results/, flash[:notice]
    assert_equal 42, Grade.joins(:assessment).find_by!(assessments: { title: "Exam" }).points
    Assessment.destroy_all
    assert_no_difference [ "Assessment.count", "Grade.count" ] do
      upload("8", "51")
    end
    assert_match /No scores were changed/, flash[:alert]
  end

  private

  def upload(classwork, exam)
    Tempfile.create([ "results", ".csv" ]) do |file|
      file.write("admission_number,Class Work,Class Test,Project,Mid Term,Exam\n#{students(:visible).admission_number},#{classwork},,,,#{exam}\n")
      file.flush
      post import_exam_results_path, params: @filters.merge(file: Rack::Test::UploadedFile.new(file.path, "text/csv"))
    end
  end
end
