module ReportCardsHelper
  CLASSIC_PROFICIENCY_BANDS = [
    [ 80, "80–100", "High Proficiency" ],
    [ 68, "68–79", "Proficiency" ],
    [ 54, "54–67", "Approaching Proficiency" ],
    [ 40, "40–53", "Developing" ],
    [ 0, "0–39", "Emerging" ]
  ].freeze

  def classic_proficiency(score)
    return "—" if score.nil?

    CLASSIC_PROFICIENCY_BANDS.find { |minimum, _, _| score >= minimum }&.last || "—"
  end

  def report_mark(score)
    score.nil? ? "—" : number_with_precision(score, precision: 1, strip_insignificant_zeros: true)
  end
end
