require "test_helper"

class StudentDeletionTest < ActionDispatch::IntegrationTest
  test "admin deletes an enrolled student and disables linked login" do
    sign_in(users(:admin))
    student = students(:visible)
    enrollment_ids = student.enrollments.pluck(:id)
    login = User.create!(school: student.school, student: student, role: :student, first_name: "Student", last_name: "Login", email: "delete-student@example.com", password: "Password123!")
    get students_path
    assert_select "form[action=?]", student_path(student)
    assert_difference "Student.count", -1 do
      delete student_path(student)
    end
    assert_redirected_to students_path
    assert_not Enrollment.where(id: enrollment_ids).exists?
    assert_not login.reload.active?
    assert_nil login.student_id
    assert Student.exists?(students(:hidden).id)
  end

  test "teacher cannot delete students" do
    sign_in(users(:teacher_user))
    get students_path
    assert_select "form[action=?]", student_path(students(:visible)), count: 0
    assert_no_difference "Student.count" do
      delete student_path(students(:visible))
    end
    assert_redirected_to root_path
  end

  test "admin cannot delete students from another school" do
    sign_in(users(:admin))
    school = School.create!(name: "Other", code: "OTHER")
    student = school.students.create!(admission_number: "OTHER1", first_name: "Other", last_name: "Student", gender: :undisclosed)
    assert_no_difference "Student.count" do
      delete student_path(student)
    end
    assert_response :not_found
  end

  test "billing records block deletion without removing enrollments" do
    sign_in(users(:admin))
    student = students(:visible)
    fee = FeeStructure.create!(school: student.school, academic_year: academic_years(:current), name: "School fee", amount: 100, due_on: Date.current)
    student.invoices.create!(fee_structure: fee, amount: 100, due_on: Date.current)
    assert_no_difference [ "Student.count", "Enrollment.count", "Invoice.count" ] do
      delete student_path(student)
    end
    assert_redirected_to students_path
    assert_match /billing records/, flash[:alert]
  end

  private

  def sign_in(user)
    post session_path, params: { session: { school_code: user.school.code, email: user.email, password: "Password123!" } }
  end
end
