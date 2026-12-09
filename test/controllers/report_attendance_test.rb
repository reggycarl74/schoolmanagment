require "test_helper"

class ReportAttendanceTest < ActionDispatch::IntegrationTest
  setup do
    user = users(:teacher_user)
    post session_path, params: { session: { school_code: user.school.code, email: user.email, password: "Password123!" } }
    @student = students(:visible)
    @term = terms(:first)
    @term.update!(starts_on: nil, ends_on: nil)
  end

  test "teacher saves and updates attendance on all report templates" do
    save_attendance("48", "50")
    assert_redirected_to report_card_path(@student, term_id: @term.id)
    assert_equal 48, @student.report_attendances.find_by!(term: @term).days_present
    Classroom.report_templates.each_key do |template|
      classrooms(:assigned).update!(report_template: template)
      get report_card_path(@student, term_id: @term.id)
      assert_response :success
      assert_select "input[name='report_attendance[days_present]'][value='48']"
      assert_match /(?:ATTENDANCE:|Attendance:)\s*48/, response.body
    end
    assert_no_difference "ReportAttendance.count" do
      save_attendance("0", "50")
    end
    assert_equal 0, @student.report_attendances.find_by!(term: @term).days_present
  end

  test "invalid totals preserve saved attendance" do
    save_attendance("48", "50")
    [ [ "51", "50" ], [ "-1", "50" ], [ "1.5", "50" ], [ "3", "" ] ].each do |present, possible|
      save_attendance(present, possible)
      assert flash[:alert].present?
      assert_equal 48, @student.report_attendances.find_by!(term: @term).days_present
    end
  end

  test "blank fields clear override without changing register" do
    save_attendance("48", "50")
    assert_no_difference "AttendanceRecord.count" do
      assert_difference "ReportAttendance.count", -1 do
        save_attendance("", "")
      end
    end
  end

  test "teacher cannot change another class student" do
    assert_no_difference "ReportAttendance.count" do
      patch attendance_report_card_path(students(:hidden), term_id: @term.id), params: { report_attendance: { days_present: 48, days_possible: 50 } }
    end
    assert_response :not_found
  end

  test "student cannot edit attendance" do
    delete session_path
    user = User.create!(school: @student.school, student: @student, role: :student, first_name: "Student", last_name: "User", email: "attendance@example.test", password: "Password123!")
    post session_path, params: { session: { school_code: user.school.code, email: user.email, password: "Password123!" } }
    assert_no_difference "ReportAttendance.count" do
      save_attendance("48", "50")
    end
    assert_redirected_to root_path
  end

  private

  def save_attendance(present, possible)
    patch attendance_report_card_path(@student, term_id: @term.id), params: { report_attendance: { days_present: present, days_possible: possible } }
  end
end
