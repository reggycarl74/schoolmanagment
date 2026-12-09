require "test_helper"

class ReportStudentCapitalizationTest < ActionDispatch::IntegrationTest
  test "all report templates display uppercase student names without modifying records" do
    user = users(:admin)
    post session_path, params: { session: { school_code: user.school.code, email: user.email, password: "Password123!" } }
    student = students(:visible)
    student.update!(first_name: "Ama Akua", last_name: "Osei-Nhyira")
    Classroom.report_templates.each_key do |template|
      classrooms(:assigned).update!(report_template: template)
      get report_card_path(student), params: { term_id: terms(:first).id }
      assert_response :success
      assert_includes response.body, "AMA AKUA OSEI-NHYIRA"
      assert_equal "Ama Akua", student.reload.first_name
      assert_equal "Osei-Nhyira", student.last_name
    end
  end
end
