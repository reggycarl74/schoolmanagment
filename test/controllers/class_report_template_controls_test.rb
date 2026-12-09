require "test_helper"

class ClassReportTemplateControlsTest < ActionDispatch::IntegrationTest
  test "admin switches report templates for one class only" do
    sign_in(users(:admin))
    classroom = classrooms(:assigned)
    other = Classroom.where.not(id: classroom.id).first!
    original_template = other.report_template
    get assessment_settings_path(classroom_id: classroom.id)
    assert_select "select[name=report_template] option", count: 3
    Classroom.report_templates.each_key do |template|
      assert_no_difference [ "Grade.count", "Assessment.count" ] do
        post assessment_settings_path, params: { setting_type: "classroom", classroom_id: classroom.id, report_template: template, result_entry_term_id: terms(:first).id }
      end
      assert_redirected_to assessment_settings_path(classroom_id: classroom.id)
      assert_equal template, classroom.reload.report_template
      assert_equal original_template, other.reload.report_template
      get report_card_path(students(:visible), term_id: terms(:first).id)
      assert_response :success
      assert_select ".terminal-report", count: template == "classic" ? 1 : 0
    end
  end

  test "invalid template does not update class controls" do
    sign_in(users(:admin))
    classroom = classrooms(:assigned)
    before = classroom.attributes
    post assessment_settings_path, params: { setting_type: "classroom", classroom_id: classroom.id, report_template: "invalid" }
    assert_redirected_to assessment_settings_path(classroom_id: classroom.id)
    assert_match /valid report template/, flash[:alert]
    assert_equal before, classroom.reload.attributes
  end

  test "teachers cannot switch templates" do
    sign_in(users(:teacher_user))
    classroom = classrooms(:assigned)
    before = classroom.report_template
    post assessment_settings_path, params: { setting_type: "classroom", classroom_id: classroom.id, report_template: "jhs_detailed" }
    assert_redirected_to root_path
    assert_equal before, classroom.reload.report_template
  end

  private

  def sign_in(user)
    post session_path, params: { session: { school_code: user.school.code, email: user.email, password: "Password123!" } }
  end
end
