require "test_helper"

class RemarkTemplateImportsControllerTest < ActionDispatch::IntegrationTest
  self.fixture_table_names = %w[schools users]

  test "administrator downloads the sample and imports remarks" do
    sign_in(users(:admin))
    get report_card_remark_templates_path
    assert_select "a", text: "Download sample CSV"
    get import_template_report_card_remark_templates_path
    assert_response :success
    assert_equal RemarkTemplateCsvImport.template, response.body

    Tempfile.create([ "remarks", ".csv" ]) do |file|
      file.write("title,remark\nWell done,Well done this term.\n")
      file.flush
      assert_difference "ReportCardRemarkTemplate.count", 1 do
        post import_report_card_remark_templates_path, params: { file: Rack::Test::UploadedFile.new(file.path, "text/csv") }
      end
    end
    assert_redirected_to report_card_remark_templates_path
    assert_match "1 added, 0 updated", flash[:notice]
  end

  test "teacher cannot import or download the sample" do
    sign_in(users(:teacher_user))
    post import_report_card_remark_templates_path
    assert_redirected_to root_path
    get import_template_report_card_remark_templates_path
    assert_redirected_to root_path
  end

  private

  def sign_in(user)
    post session_path, params: { session: { school_code: user.school.code, email: user.email, password: "Password123!" } }
  end
end
