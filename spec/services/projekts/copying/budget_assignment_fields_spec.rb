require "rails_helper"

describe Projekts::CopyService do
  it "copies the assignment fields with their values, not the assignments" do
    investment = create(:budget_investment)
    field = create(:budget_assignment_field, budget: investment.budget, name: "Department",
                                             value_names: %w[Parks Roads], editable_by_valuators: true)
    create(:budget_assignment_field, budget: investment.budget, name: "Submitted via")
    investment.update_field_assignments({ field.id.to_s => field.values.first.id.to_s })

    copy = create(:projekt)
    result = described_class.call(source: investment.budget.projekt_phase.projekt, copy: copy)

    expect(result).to be_success
    copied = Budget.find_by(projekt_phase_id: copy.projekt_phases.ids).assignment_fields
    expect(copied.map(&:name)).to eq ["Department", "Submitted via"]
    expect(copied.map(&:editable_by_valuators)).to eq [true, false]
    expect(copied.first.values.map(&:name)).to eq %w[Parks Roads]
    expect(copied.first.id).not_to eq field.id
    expect(copied.first.assignments).to be_empty
    expect(field.reload.values.count).to eq 2
  end
end
