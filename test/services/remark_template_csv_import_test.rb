require "test_helper"
require "stringio"

class RemarkTemplateCsvImportTest < ActiveSupport::TestCase
  self.fixture_table_names = %w[schools users]

  test "sample CSV imports and re-importing updates instead of duplicating" do
    result = import(RemarkTemplateCsvImport.template)
    assert_equal RemarkTemplateCsvImport::SAMPLE_ROWS.size, result[:created]
    assert_no_difference "ReportCardRemarkTemplate.count" do
      assert_equal RemarkTemplateCsvImport::SAMPLE_ROWS.size, import(RemarkTemplateCsvImport.template)[:updated]
    end
    assert_equal "conduct", ReportCardRemarkTemplate.find_by!(title: "Well behaved").kind
  end

  test "blank category and available use defaults and update keeps existing values" do
    import("title,remark,category,available\nKeep going,Keep it up.,conduct,no\n")
    import("title,remark\nkeep going,Keep it up please.\n")
    template = ReportCardRemarkTemplate.find_by!(title: "Keep going")
    assert_equal "Keep it up please.", template.body
    assert_equal "conduct", template.kind
    assert_not template.active

    import("title,remark,category,available\nNew one,Nice work.,,\n")
    template = ReportCardRemarkTemplate.find_by!(title: "New one")
    assert_equal "homeroom_teacher", template.kind
    assert template.active
  end

  test "an invalid row rolls back the whole file" do
    content = "title,remark,category\nGood,Good work.,homeroom_teacher\nBad,Bad.,principal\n"
    assert_no_difference "ReportCardRemarkTemplate.count" do
      error = assert_raises(RemarkTemplateCsvImport::Error) { import(content) }
      assert_match "Row 3: category must be one of", error.message
    end
  end

  test "rejects missing columns, blank remarks, duplicates, and empty files" do
    [ "title\nGood\n", "title,remark\nGood,\n", "title,remark\nA,x\na,y\n", "title,remark\n", "" ].each do |content|
      assert_raises(RemarkTemplateCsvImport::Error) { import(content) }
    end
    assert_raises(RemarkTemplateCsvImport::Error) do
      RemarkTemplateCsvImport.new(school: schools(:demo), author: users(:admin), file: nil).call
    end
  end

  private

  def import(content)
    RemarkTemplateCsvImport.new(school: schools(:demo), author: users(:admin), file: StringIO.new(content)).call
  end
end
