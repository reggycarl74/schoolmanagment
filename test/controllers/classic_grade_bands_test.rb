require "test_helper"

class ClassicGradeBandsTest < ActionDispatch::IntegrationTest
  setup do
    user = users(:admin)
    post session_path, params: { session: { school_code: user.school.code, email: user.email, password: "Password123!" } }
    @school = schools(:demo)
    @classroom = classrooms(:assigned)
    @classroom.update!(report_template: :classic)
    @school.grading_scales.destroy_all
    course = course_sections(:assigned_math)
    enrollment = students(:visible).enrollments.find_by!(classroom: @classroom)
    [ [ :assignment, 80 ], [ :exam, 60 ] ].each do |kind, points|
      assessment = course.assessments.create!(title: kind.to_s, kind: kind, maximum_points: 100, weight: 1)
      assessment.grades.create!(enrollment: enrollment, points: points)
    end
  end

  test "classic report uses class bands for fifty fifty total and grading key" do
    @school.grading_scales.create!(letter: "A", minimum_percentage: 0, remark: "School default")
    @school.grading_scales.create!(classroom: @classroom, letter: "3", minimum_percentage: 70, remark: "High")
    @school.grading_scales.create!(classroom: @classroom, letter: "4", minimum_percentage: 0, remark: "Average")
    view_report
    assert_select ".terminal-scores tbody td", text: "70"
    assert_select ".terminal-scores tbody td", text: "High"
    assert_select ".terminal-grading li", text: "70–100 = 3 · High"
    assert_select ".terminal-grading li", count: 2
    assert_select ".terminal-grading", text: /School default/, count: 0
    @school.grading_scales.find_by!(classroom: @classroom, letter: "3").update!(minimum_percentage: 71)
    view_report
    assert_select ".terminal-scores tbody td", text: "Average"
  end

  test "school defaults apply when class has no bands" do
    @school.grading_scales.create!(letter: "B", minimum_percentage: 70, remark: "Default remark")
    view_report
    assert_select ".terminal-scores tbody td", text: "Default remark"
    assert_select ".terminal-grading li", text: "70–100 = B · Default remark"
  end

  private

  def view_report
    get report_card_path(students(:visible)), params: { term_id: terms(:first).id }
    assert_response :success
  end
end
