require "test_helper"

class StudentSearchTest < ActionDispatch::IntegrationTest
  test "search matches full names and admission numbers and escapes wildcards" do
    sign_in(users(:admin))
    [ "Visible Student", "V001" ].each do |query|
      get students_path(q: query)
      assert_response :success
      assert_select "a[href=?]", student_path(students(:visible))
      assert_select "a[href=?]", student_path(students(:hidden)), count: 0
    end
    get students_path(q: "%")
    assert_select "a[href=?]", student_path(students(:visible)), count: 0
    assert_match /No students match your search/, response.body
  end

  test "teacher search remains restricted to assigned students" do
    sign_in(users(:teacher_user))
    get students_path(q: students(:hidden).admission_number)
    assert_response :success
    assert_select "a[href=?]", student_path(students(:hidden)), count: 0
  end

  test "class filter works alone and with a name" do
    sign_in(users(:admin))
    get students_path(classroom_id: classrooms(:assigned).id)
    assert_response :success
    assert_select "a[href=?]", student_path(students(:visible))
    assert_select "a[href=?]", student_path(students(:hidden)), count: 0
    assert_select "select[name=classroom_id] option[selected][value=?]", classrooms(:assigned).id.to_s
    get students_path(classroom_id: classrooms(:assigned).id, q: "Hidden")
    assert_match /No students match your search/, response.body
    get students_path(classroom_id: classrooms(:assigned).id, q: "Visible")
    assert_select "a[href=?]", student_path(students(:visible))
  end

  test "teacher class filter excludes unassigned classes" do
    sign_in(users(:teacher_user))
    get students_path
    assert_select "select[name=classroom_id] option[value=?]", classrooms(:unassigned).id.to_s, count: 0
    get students_path(classroom_id: classrooms(:unassigned).id)
    assert_response :not_found
  end

  private

  def sign_in(user)
    post session_path, params: { session: { school_code: user.school.code, email: user.email, password: "Password123!" } }
  end
end
