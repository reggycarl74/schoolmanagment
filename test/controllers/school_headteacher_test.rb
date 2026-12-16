require "test_helper"

class SchoolHeadteacherTest < ActionDispatch::IntegrationTest
  test "administrator saves a schoolwide name displayed on every report template" do
    sign_in(users(:admin))
    get school_setting_path
    assert_response :success
    assert_select 'input[name="school[headteacher_name]"]'
    patch school_setting_path, params: { school: { headteacher_name: "  Mrs. Jane Doe  " } }
    assert_redirected_to school_setting_path
    assert_equal "Mrs. Jane Doe", schools(:demo).reload.headteacher_name

    Classroom.report_templates.keys.each do |template|
      classrooms(:assigned).update!(report_template: template)
      get report_card_path(students(:visible), term_id: terms(:first).id)
      assert_response :success
      assert_select '[aria-label="Headteacher name"]', text: "Mrs. Jane Doe", count: 1
      assert_select '[aria-label="Headteacher signature space"]', count: 1
      assert_select '[aria-label="Class teacher signature space"]', count: 0
      assert_select '[aria-label="Report signatures"]', text: /HEADTEACHER'S SIGNATURE/
      assert_no_match(/HEADMASTER|HEADMISTRESS|CLASS TEACHER'S SIGNATURE/, response.body)
    end

    patch school_setting_path, params: { school: { headteacher_name: "" } }
    assert_nil schools(:demo).reload.headteacher_name
  end

  test "teacher cannot change the schoolwide headteacher name" do
    sign_in(users(:teacher_user))
    patch school_setting_path, params: { school: { headteacher_name: "Unauthorized" } }
    assert_response :redirect
    assert_nil schools(:demo).reload.headteacher_name
  end

  private

  def sign_in(user)
    post session_path, params: { session: { school_code: user.school.code, email: user.email, password: "Password123!" } }
  end
end
