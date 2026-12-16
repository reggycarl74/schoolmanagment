require "test_helper"

class ReportCurrentAssessmentsTest < ActionDispatch::IntegrationTest
  test "report counts current thirty seventy assessments without deleting older marks" do
    user = users(:admin)
    post session_path, params: { session: { school_code: user.school.code, email: user.email, password: "Password123!" } }
    classroom = classrooms(:assigned)
    classroom.update!(report_template: :jhs_detailed)
    course = course_sections(:assigned_math)
    enrollment = enrollments(:visible)
    definitions = [ [ "Weekly", 10, :assignment ], [ "Monthly", 10, :assignment ], [ "Presentation", 10, :project ], [ "EXAM", 70, :exam ] ]
    definitions.each_with_index do |(title, maximum, kind), index|
      classroom.school.assessment_components.create!(classroom: classroom, title: title, maximum_points: maximum, kind: kind, position: index + 1, active: true)
      assessment = course.assessments.create!(title: title == "EXAM" ? "Exam" : title, maximum_points: maximum, weight: 1, kind: kind)
      assessment.grades.create!(enrollment: enrollment, points: maximum)
    end
    old = course.assessments.create!(title: "Old Mid Term", maximum_points: 50, weight: 1, kind: :exam)
    old.grades.create!(enrollment: enrollment, points: 50)
    assert_no_difference [ "Grade.count", "Assessment.count" ] do
      get report_card_path(students(:visible), term_id: terms(:first).id)
    end
    assert_response :success
    assert_select "tbody tr" do
      assert_select "td", text: "30"
      assert_select "td", text: "70"
      assert_select "td", text: "100"
    end
    assert_select "p", text: "150", count: 0
    assert old.grades.exists?
  end
end
