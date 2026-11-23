require "test_helper"

class ClassicReportLayoutTest < ActionDispatch::IntegrationTest
  setup do
    user = users(:admin)
    post session_path, params: { session: { school_code: user.school.code, email: user.email, password: "Password123!" } }
  end

  test "classic report uses fifty fifty scores and sample proficiency bands" do
    course = course_sections(:assigned_math)
    enrollment = students(:visible).enrollments.find_by!(classroom: course.classroom)
    [ [ :assignment, 80 ], [ :exam, 60 ] ].each do |kind, points|
      assessment = course.assessments.create!(title: kind.to_s, kind: kind, maximum_points: 100, weight: 1, due_on: Date.new(2026, 10, 1))
      assessment.grades.create!(enrollment: enrollment, points: points)
    end
    get report_card_path(students(:visible)), params: { term_id: terms(:first).id }
    assert_response :success
    assert_select ".terminal-report h2", "Terminal Progress Report"
    assert_select ".terminal-scores thead th", text: "Class score 50"
    assert_select ".terminal-scores tbody tr" do
      assert_select "td", text: "40"
      assert_select "td", text: "30"
      assert_select "td", text: "70"
      assert_select "td", text: "Proficiency"
    end
    assert_select ".terminal-grading li", 5
    assert_select ".terminal-remarks", text: /STUDENT'S CONDUCT/
    assert_select 'select[name="report_card_comment[kind]"] option[value=conduct]'
    if ENV["SAVE_REPORT_PREVIEW"]
      html = response.body.gsub(/<script\b[^>]*>.*?<\/script>/m, "")
      html = html.gsub(/<link[^>]*rel="stylesheet"[^>]*>/, "<style>#{Rails.root.join('app/assets/builds/tailwind.css').read + Rails.root.join('app/assets/stylesheets/terminal_report.css').read}</style>")
      Rails.root.join("tmp/classic-report-preview.html").write(html)
    end
  end

  test "missing exam marks are not printed as a completed zero score" do
    course = course_sections(:assigned_math)
    assessment = course.assessments.create!(title: "Classwork", kind: :assignment, maximum_points: 50, weight: 1, due_on: Date.new(2026, 10, 1))
    assessment.grades.create!(enrollment: students(:visible).enrollments.find_by!(classroom: course.classroom), points: 40)
    get report_card_path(students(:visible)), params: { term_id: terms(:first).id }
    assert_response :success
    assert_select ".terminal-scores tbody td", text: "—", count: 3
  end
end
