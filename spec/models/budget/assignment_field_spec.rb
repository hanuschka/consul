require "rails_helper"

describe Budget::AssignmentField do
  let(:investment) { create(:budget_investment) }
  let(:budget) { investment.budget }
  let(:field) do
    create(:budget_assignment_field, budget: budget, name: "Department", value_names: %w[Parks Roads])
  end
  let(:parks) { field.values.first }
  let(:roads) { field.values.second }

  def assign(value)
    investment.update_field_assignments({ value.field_id.to_s => value.id.to_s })
  end

  it "allows six fields per budget and no more" do
    create_list(:budget_assignment_field, 6, budget: budget)
    seventh = described_class.new(budget: budget, name: "Seventh")

    expect(described_class.available_for?(budget)).to be false
    expect(seventh).not_to be_valid
    expect(seventh.errors).to be_of_kind(:base, :too_many_fields)
    expect(budget.assignment_fields.first.update(name: "Renamed")).to be true
    expect(build(:budget_assignment_field)).to be_valid
  end

  it "needs a name of its own within the budget" do
    field

    expect(build(:budget_assignment_field, budget: budget, name: " department ")).not_to be_valid
    expect(build(:budget_assignment_field, name: "Department")).to be_valid
    expect(build(:budget_assignment_field, budget: budget, name: "")).not_to be_valid
  end

  it "refuses the same value twice but lets two values swap their names" do
    twice = field.update(values_attributes: [{ name: "parks" }])
    expect(twice).to be false

    swapped = field.reload.update(values_attributes: [{ id: parks.id, name: "Roads" },
                                                      { id: roads.id, name: "Parks" }])
    expect(swapped).to be true
    expect(field.reload.values.map(&:name)).to eq %w[Roads Parks]
  end

  it "keeps the assignments when the field and the value are renamed" do
    assign(parks)

    field.update!(name: "Office", values_attributes: [{ id: parks.id, name: "Green areas" }])

    expect(investment.reload.assigned_value(field).name).to eq "Green areas"
  end

  it "takes the assignments along when a value is removed, the investment stays" do
    other = create(:budget_investment, heading: investment.heading)
    assign(parks)
    other.update_field_assignments({ field.id.to_s => roads.id.to_s })

    field.update!(values_attributes: [{ id: parks.id, _destroy: "1" }])

    expect(investment.reload.assigned_value(field)).to be_nil
    expect(other.reload.assigned_value(field)).to eq roads
  end

  it "takes values and assignments along when the field is deleted, the investment stays" do
    assign(parks)

    field.destroy!

    expect(investment.reload.field_assignments).to be_empty
    expect(Budget::AssignmentValue.where(field_id: field.id)).to be_empty
  end

  it "goes with its budget" do
    assign(parks)
    projekt_phase = budget.projekt_phase

    expect { projekt_phase.destroy! }.to change(described_class, :count).by(-1)
                                     .and change(Budget::FieldAssignment, :count).by(-1)
  end

  describe "assigning a value to an investment" do
    it "sets, changes and clears the value" do
      expect(assign(parks)).to be true
      expect(investment.assigned_value(field)).to eq parks

      expect(assign(roads)).to be true
      expect(investment.assigned_value(field)).to eq roads
      expect(investment.field_assignments.count).to eq 1

      expect(investment.update_field_assignments({ field.id.to_s => "" })).to be true
      expect(investment.assigned_value(field)).to be_nil
    end

    it "leaves fields alone that were not sent" do
      assign(parks)

      expect(investment.update_field_assignments({})).to be true
      expect(investment.assigned_value(field)).to eq parks
    end

    it "saves nothing at all when one of the values no longer exists" do
      second = create(:budget_assignment_field, budget: budget, value_names: %w[Online])
      gone = second.values.first.destroy!

      saved = investment.update_field_assignments({ field.id.to_s => parks.id.to_s,
                                                    second.id.to_s => gone.id.to_s })

      expect(saved).to be false
      expect(investment.reload.field_assignments).to be_empty
    end

    it "refuses values of another field and fields of another budget" do
      foreign = create(:budget_assignment_field, value_names: %w[Foreign])

      value = foreign.values.first

      expect(investment.update_field_assignments({ field.id.to_s => value.id.to_s })).to be false
      expect(Budget::FieldAssignment.new(investment: investment, field: foreign, value: value))
        .not_to be_valid
    end

    it "survives hiding and restoring the investment" do
      assign(parks)

      investment.hide
      investment.restore

      expect(investment.reload.assigned_value(field)).to eq parks
    end
  end
end
