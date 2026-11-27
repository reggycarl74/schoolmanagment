require "test_helper"

class StaffStatusTest < ActionDispatch::IntegrationTest
  test "admin can deactivate and reactivate staff without removing assignments" do
    sign_in(users(:admin))
    get teachers_path
    assert_response :success
    assert_select "form[action=?]", update_status_teacher_path(teachers(:one))
    assert_no_difference "TeachingAssignment.count" do
      patch update_status_teacher_path(teachers(:one)), params: { teacher: { active: "false" } }
    end
    assert_redirected_to teachers_path
    assert_not teachers(:one).reload.active?
    assert users(:teacher_user).reload.active?
    patch update_status_teacher_path(teachers(:one)), params: { teacher: { active: "true" } }
    assert teachers(:one).reload.active?
  end

  test "inactive staff cannot sign in and existing sessions lose access" do
    sign_in(users(:teacher_user))
    teachers(:one).update!(active: false)
    get root_path
    assert_redirected_to new_session_path
    sign_in(users(:teacher_user))
    assert_response :unprocessable_entity
    teachers(:one).update!(active: true)
    sign_in(users(:teacher_user))
    assert_response :redirect
  end

  test "only the owning school admin can change staff status" do
    sign_in(users(:teacher_user))
    patch update_status_teacher_path(teachers(:one)), params: { teacher: { active: "false" } }
    assert_redirected_to root_path
    assert teachers(:one).reload.active?
    delete session_path
    sign_in(users(:admin))
    other = School.create!(name: "Other", code: "OTHER")
    teacher = other.teachers.create!(first_name: "Other", last_name: "Teacher", employee_number: "1")
    patch update_status_teacher_path(teacher), params: { teacher: { active: "false" } }
    assert_response :not_found
    assert teacher.reload.active?
    patch update_status_teacher_path(teachers(:one)), params: { teacher: { active: "invalid" } }
    assert teachers(:one).reload.active?
  end

  private

  def sign_in(user)
    post session_path, params: { session: { school_code: user.school.code, email: user.email, password: "Password123!" } }
  end
end
