require "rails_helper"

describe BudgetInvestmentsQuery do
  let(:budget) { create(:budget, :with_heading) }
  let(:field) { create(:budget_assignment_field, budget: budget, value_names: %w[roads Parks]) }
  let(:roads) { field.values.first }
  let(:parks) { field.values.second }
  let!(:in_roads) { investment_with(roads) }
  let!(:without) { investment_with(nil) }
  let!(:in_parks) { investment_with(parks) }

  def investment_with(value)
    create(:budget_investment, heading: budget.heading).tap do |investment|
      investment.update_field_assignments({ field.id.to_s => value.id.to_s }) if value
    end
  end

  def result(params)
    described_class.call(budget.investments.with_hidden.order(id: :desc),
                         ActionController::Parameters.new(params))
  end

  def key(assignment_field = field)
    "assignment_field_#{assignment_field.id}"
  end

  it "filters by one or several values" do
    expect(result(key => [parks.id.to_s])).to contain_exactly(in_parks)
    expect(result(key => [parks.id.to_s, roads.id.to_s])).to contain_exactly(in_parks, in_roads)
    expect(result(key => [""])).to contain_exactly(in_parks, in_roads, without)
  end

  it "finds the investments without a value, alone or together with a value" do
    expect(result(key => ["none"])).to contain_exactly(without)
    expect(result(key => ["none", roads.id.to_s])).to contain_exactly(without, in_roads)
  end

  it "combines the filters of two fields and the search" do
    second = create(:budget_assignment_field, budget: budget, value_names: %w[Online])
    online = second.values.first
    Budget::Investment.find(in_parks.id).update_field_assignments({ second.id.to_s => online.id.to_s })
    either = [parks.id.to_s, roads.id.to_s]

    expect(result(key => either, key(second) => ["none"])).to contain_exactly(in_roads)
    expect(result(key => ["none", parks.id.to_s], "title__search" => in_parks.title))
      .to contain_exactly(in_parks)
  end

  it "sorts by the value in both directions, those without a value last" do
    expect(result(sort_by: key, sort_direction: "asc").to_a).to eq [in_parks, in_roads, without]
    expect(result(sort_by: key, sort_direction: "desc").to_a).to eq [in_roads, in_parks, without]
  end

  describe "the filter by reviewer" do
    let(:group) { ValuatorGroup.create!(name: "Building office") }
    let(:anna) { create(:valuator, valuator_group: group) }
    let(:bert) { create(:valuator) }

    before do
      in_roads.valuators << bert
      in_parks.valuator_groups << group
    end

    it "finds the proposals of a person, also those assigned through the group" do
      expect(result(valuator: ["valuator_#{bert.id}"])).to contain_exactly(in_roads)
      expect(result(valuator: ["valuator_#{anna.id}"])).to contain_exactly(in_parks)
      expect(result(valuator: ["valuator_#{anna.id}", "valuator_#{bert.id}"]))
        .to contain_exactly(in_parks, in_roads)
    end

    it "finds the proposals of a group" do
      expect(result(valuator: ["group_#{group.id}"])).to contain_exactly(in_parks)
    end

    it "finds those with neither a reviewer nor a group, alone or together with a reviewer" do
      expect(result(valuator: ["none"])).to contain_exactly(without)
      expect(result(valuator: ["none", "valuator_#{bert.id}"])).to contain_exactly(without, in_roads)
    end

    it "works together with the search and finds nothing for an unknown value" do
      expect(result(valuator: ["none"], "title__search" => without.title)).to contain_exactly(without)
      expect(result(valuator: ["valuator_x"])).to be_empty
    end
  end

  it "ignores a sort key it does not know" do
    expect(result(sort_by: "assignment_field_1; DROP TABLE users").to_a).to eq [in_parks, without, in_roads]
  end
end
