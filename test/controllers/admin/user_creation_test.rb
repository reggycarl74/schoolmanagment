require "test_helper"

class Admin::UserCreationTest < ActionDispatch::IntegrationTest
  setup do
    sign_in(users(:admin))
    @attributes = { first_name: "New", last_name: "User", email: "new@example.test", role: "registrar", password: "NewPassword123!", password_confirmation: "NewPassword123!" }
  end

  test "admin can open the form and create an active user who can sign in" do
    get admin_users_path
    assert_select "a[href=?]", new_admin_user_path
    get new_admin_user_path
    assert_response :success
    assert_select 'select[name="user[role]"] option:not([value=""])', count: User.roles.size
    assert_difference "User.count", 1 do
      post admin_users_path, params: { user: @attributes.merge(school_id: 0, active: false) }
    end
    assert_redirected_to admin_users_path
    user = User.find_by!(email: @attributes[:email])
    assert_equal schools(:demo), user.school
    assert user.active?
    assert user.registrar?
    assert user.authenticate(@attributes[:password])
    get admin_users_path
    assert_response :success
    delete session_path
    post session_path, params: { session: { school_code: user.school.code, email: user.email, password: @attributes[:password] } }
    assert_redirected_to root_path
  end

  test "invalid password duplicate email and invalid role are rejected" do
    [ { password_confirmation: "different" }, { email: users(:admin).email }, { role: "invalid" }, { password_confirmation: "" }, { password: "short", password_confirmation: "short" } ].each do |invalid|
      assert_no_difference "User.count" do
        post admin_users_path, params: { user: @attributes.merge(invalid) }
      end
      assert_response :unprocessable_entity
      assert_select "input[type=password][value]", count: 0
    end
  end

  test "teacher profile can be linked without replacing an existing login" do
    teacher = schools(:demo).teachers.create!(first_name: "New", last_name: "Teacher", employee_number: "NEW-TEACHER")
    post admin_users_path, params: { user: @attributes.merge(role: "teacher", teacher_id: teacher.id) }
    assert_redirected_to admin_users_path
    user = User.find_by!(email: @attributes[:email])
    assert_equal user, teacher.reload.user
    assert_no_difference "User.count" do
      post admin_users_path, params: { user: @attributes.merge(email: "second@example.test", role: "teacher", teacher_id: teacher.id) }
    end
    assert_response :unprocessable_entity
    assert_equal user, teacher.reload.user
  end

  test "student account links only its school profile" do
    post admin_users_path, params: { user: @attributes.merge(role: "student", student_id: students(:visible).id) }
    assert_redirected_to admin_users_path
    assert_equal students(:visible), User.find_by!(email: @attributes[:email]).student
    school = School.create!(name: "Other", code: "OTHER")
    teacher = school.teachers.create!(first_name: "Other", last_name: "Teacher", employee_number: "T1")
    assert_no_difference "User.count" do
      post admin_users_path, params: { user: @attributes.merge(email: "third@example.test", role: "teacher", teacher_id: teacher.id) }
    end
    assert_response :not_found
  end

  test "non administrators cannot create accounts" do
    delete session_path
    sign_in(users(:teacher_user))
    get new_admin_user_path
    assert_redirected_to root_path
    assert_no_difference "User.count" do
      post admin_users_path, params: { user: @attributes.merge(role: "administrator") }
    end
    assert_redirected_to root_path
    delete session_path
    post admin_users_path, params: { user: @attributes }
    assert_redirected_to new_session_path
  end

  test "teacher form renders the phone input and favicon redirects to the existing icon" do
    get new_teacher_path
    assert_response :success
    assert_select 'input[type=tel][name="teacher[phone]"]'
    get "/favicon.ico"
    assert_redirected_to "/icon.png"
  end

  private

  def sign_in(user)
    post session_path, params: { session: { school_code: user.school.code, email: user.email, password: "Password123!" } }
  end
end
