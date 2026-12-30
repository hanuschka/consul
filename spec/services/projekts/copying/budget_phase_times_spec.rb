require "rails_helper"

describe Projekts::CopyService do
  it "keeps the time of day of the budget phases" do
    source_phase = create(:budget_phase)
    noon = Time.zone.local(2027, 3, 10, 12, 0)
    phases = source_phase.reload.budget.phases
    phases.valuating.update_columns(ends_at: noon - 2.hours)
    phases.publishing_prices.update_columns(starts_at: noon - 2.hours, ends_at: noon)
    phases.balloting.update_columns(starts_at: noon)

    copy = create(:projekt)
    result = described_class.call(source: source_phase.projekt, copy: copy)

    expect(result).to be_success
    copied = Budget.find_by(projekt_phase_id: copy.projekt_phases.ids)
    expect(copied.phases.publishing_prices).to have_attributes(starts_at: noon - 2.hours, ends_at: noon)
  end
end
