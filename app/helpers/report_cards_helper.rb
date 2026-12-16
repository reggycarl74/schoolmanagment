module ReportCardsHelper
  def report_logo_source
    return unless current_school.logo.attached?

    @report_logo_source ||= "data:#{current_school.logo.blob.content_type};base64,#{Base64.strict_encode64(current_school.logo.download)}"
  end

  CLASSIC_PROFICIENCY_BANDS = [
    [ 80, "80–100", "High Proficiency" ],
    [ 68, "68–79", "Proficiency" ],
    [ 54, "54–67", "Approaching Proficiency" ],
    [ 40, "40–53", "Developing" ],
    [ 0, "0–39", "Emerging" ]
  ].freeze

  def classic_proficiency(score)
    return "—" if score.nil?

    scales = classic_grading_scales
    if scales.any?
      band = scales.find { |scale| score >= scale.minimum_percentage }
      return band&.remark.presence || band&.letter || "—"
    end

    CLASSIC_PROFICIENCY_BANDS.find { |minimum, _, _| score >= minimum }&.last || "—"
  end

  def classic_grading_scales
    @classic_grading_scales ||= current_school.grading_scales_for(@classroom).order(minimum_percentage: :desc).to_a
  end

  def classic_grading_key
    scales = classic_grading_scales
    return CLASSIC_PROFICIENCY_BANDS.map { |_, range, label| [ range, label ] } if scales.empty?

    scales.each_with_index.map do |scale, index|
      minimum = number_with_precision(scale.minimum_percentage, precision: 2, strip_insignificant_zeros: true)
      range = index.zero? ? "#{minimum}–100" : "#{minimum}–<#{number_with_precision(scales[index - 1].minimum_percentage, precision: 2, strip_insignificant_zeros: true)}"
      label = [ scale.letter, scale.remark.presence ].compact.join(" · ")
      [ range, label ]
    end
  end

  def report_mark(score)
    score.nil? ? "—" : number_with_precision(score, precision: 0)
  end
end
