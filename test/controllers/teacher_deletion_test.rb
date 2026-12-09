require "test_helper"

class TeacherDeletionTest < ActionDispatch::IntegrationTest
  test "admin deletes profile and assignments but preserves students and courses" do
    sign_in(users(:admin))
    teacher = teachers(:one)
    classrooms(:assigned).update!(homeroom_teacher: teacher)
    get teachers_path
    assert_select "form[action=?]", teacher_path(teacher)
    assert_no_difference [ "Student.count", "CourseSection.count" ] do
      assert_difference "Teacher.count", -1 do
        delete teacher_path(teacher)
      end
    end
    assert_redirected_to teachers_path
    assert_not users(:teacher_user).reload.active?
    assert_nil classrooms(:assigned).reload.homeroom_teacher_id
    assert_not TeachingAssignment.exists?(teacher_id: teacher.id)
  end

  test "teacher cannot delete staff" do
    sign_in(users(:teacher_user))
    assert_no_difference "Teacher.count" do
      delete teacher_path(teachers(:one))
    end
    assert_redirected_to root_path
  end

  test "admin cannot delete another schools teacher" do
    sign_in(users(:admin))
    school = School.create!(name: "Other", code: "OTHER")
    teacher = school.teachers.create!(first_name: "Other", last_name: "Teacher", employee_number: "1")
    assert_no_difference "Teacher.count" do
      delete teacher_path(teacher)
    end
    assert_response :not_found
  end

  private

  def sign_in(user)
    post session_path, params: { session: { school_code: user.school.code, email: user.email, password: "Password123!" } }
  end
end
