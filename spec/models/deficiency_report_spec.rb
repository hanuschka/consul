require "rails_helper"

describe DeficiencyReport do
  it "has a valid factory" do
    expect(build(:deficiency_report)).to be_valid
  end

  describe "place on the map" do
    let(:key) { "deficiency_reports.map_location_required" }

    def report_without_place
      build(:deficiency_report).tap { |report| report.map_location = nil }
    end

    it "is required while the setting is on" do
      set_setting(key, true)
      report = report_without_place

      expect(report.map_location_required?).to be(true)
      expect(report.save).to be(false)
      expect(report.errors).to include(:map_location)
    end

    # Switched off in /adm the setting keeps its row and stores an empty value.
    it "is optional once the setting is switched off" do
      Setting.find_by!(key: key).update_column(:value, "")
      report = report_without_place

      expect(report.map_location_required?).to be(false)
      expect(report.save).to be(true)
    end

    it "stays required where the setting was never stored" do
      Setting.where(key: key).delete_all

      expect(report_without_place.map_location_required?).to be(true)
    end
  end

  describe "intake channel" do
    describe "#intake_channel_required?" do
      it "is false while the setting is off" do
        create(:deficiency_report_intake_channel)
        set_setting("deficiency_reports.intake_channel_required_for_on_behalf_of", false)

        expect(build(:deficiency_report, :on_behalf_of).intake_channel_required?).to be(false)
      end

      it "is false for a report the citizen filed themselves" do
        create(:deficiency_report_intake_channel)
        set_setting("deficiency_reports.intake_channel_required_for_on_behalf_of", true)

        expect(build(:deficiency_report).intake_channel_required?).to be(false)
      end

      # Without this guard, switching the setting on before configuring any channel would block
      # every on-behalf-of submission behind a field nobody can fill.
      it "is false while no channel is configured" do
        set_setting("deficiency_reports.intake_channel_required_for_on_behalf_of", true)

        expect(build(:deficiency_report, :on_behalf_of).intake_channel_required?).to be(false)
      end

      it "is true for an on-behalf-of report once channels exist and the setting is on" do
        create(:deficiency_report_intake_channel)
        set_setting("deficiency_reports.intake_channel_required_for_on_behalf_of", true)

        expect(build(:deficiency_report, :on_behalf_of).intake_channel_required?).to be(true)
      end
    end

    describe "validation" do
      before { set_setting("deficiency_reports.intake_channel_required_for_on_behalf_of", true) }

      it "rejects an on-behalf-of report without a channel" do
        create(:deficiency_report_intake_channel)
        report = build(:deficiency_report, :on_behalf_of)

        expect(report).not_to be_valid
        expect(report.errors[:deficiency_report_intake_channel_id]).to be_present
      end

      it "accepts an on-behalf-of report that names a channel" do
        channel = create(:deficiency_report_intake_channel)

        expect(build(:deficiency_report, :on_behalf_of, intake_channel: channel)).to be_valid
      end
    end

    describe "default channel" do
      it "stamps a citizen submission with the configured default" do
        create(:deficiency_report_intake_channel, given_order: 1)
        default = create(:deficiency_report_intake_channel, given_order: 2, default: true)

        expect(create(:deficiency_report).intake_channel).to eq(default)
      end

      it "keeps a channel that was chosen explicitly" do
        chosen = create(:deficiency_report_intake_channel, given_order: 1)
        create(:deficiency_report_intake_channel, given_order: 2, default: true)

        expect(create(:deficiency_report, intake_channel: chosen).intake_channel).to eq(chosen)
      end

      it "leaves the channel blank while none is configured" do
        expect(create(:deficiency_report).intake_channel).to be_nil
      end

      # An on-behalf-of report under the setting has to be answered by staff, so it must not be
      # quietly stamped with the default instead.
      it "does not stamp an on-behalf-of report when the channel is mandatory" do
        create(:deficiency_report_intake_channel, default: true)
        set_setting("deficiency_reports.intake_channel_required_for_on_behalf_of", true)

        report = build(:deficiency_report, :on_behalf_of)
        report.valid?

        expect(report.intake_channel).to be_nil
      end
    end
  end

  describe "subcategory consistency" do
    let(:category) { create(:deficiency_report_category) }
    let(:subcategory) { create(:deficiency_report_subcategory, category: category) }

    it "keeps a subcategory that belongs to the report's category" do
      report = create(:deficiency_report, category: category, subcategory: subcategory)

      expect(report.subcategory).to eq(subcategory)
    end

    it "drops a subcategory that belongs to a different category" do
      report = create(:deficiency_report, category: create(:deficiency_report_category),
                      subcategory: subcategory)

      expect(report.subcategory).to be_nil
    end

    it "drops the subcategory when the report is moved to another category" do
      report = create(:deficiency_report, category: category, subcategory: subcategory)

      report.update!(category: create(:deficiency_report_category))

      expect(report.reload.subcategory).to be_nil
    end
  end

  describe "watching" do
    let(:report) { create(:deficiency_report) }
    let(:user) { create(:user) }

    describe "#watched_by?" do
      it "is true for a user with the bell on" do
        create(:deficiency_report_watch, deficiency_report: report, user: user)

        expect(report.reload.watched_by?(user)).to be(true)
      end

      it "is false for a user without a watch" do
        expect(report.watched_by?(user)).to be(false)
      end

      it "is false without a user" do
        expect(report.watched_by?(nil)).to be(false)
      end
    end

    describe ".watched_by" do
      it "returns only the reports the user watches" do
        create(:deficiency_report_watch, deficiency_report: report, user: user)
        other_report = create(:deficiency_report)

        expect(DeficiencyReport.watched_by(user)).to include(report)
        expect(DeficiencyReport.watched_by(user)).not_to include(other_report)
      end

      it "returns nothing without a user" do
        create(:deficiency_report_watch, deficiency_report: report, user: user)

        expect(DeficiencyReport.watched_by(nil)).to be_empty
      end
    end
  end

  describe ".assigned_to_officer" do
    let(:officer) { create(:deficiency_report_officer) }

    it "returns reports the officer is responsible for in person" do
      report = create(:deficiency_report, responsible: officer)

      expect(DeficiencyReport.assigned_to_officer(officer)).to contain_exactly(report)
    end

    it "returns reports assigned to one of the officer's groups" do
      group = create(:deficiency_report_officer_group)
      create(:deficiency_report_officer_group_assignment, officer: officer, officer_group: group)
      report = create(:deficiency_report, responsible: group)

      expect(DeficiencyReport.assigned_to_officer(officer)).to contain_exactly(report)
    end

    it "does not return reports assigned to a group the officer is not in" do
      create(:deficiency_report, responsible: create(:deficiency_report_officer_group))

      expect(DeficiencyReport.assigned_to_officer(officer)).to be_empty
    end

    it "does not return reports assigned to another officer" do
      create(:deficiency_report, responsible: create(:deficiency_report_officer))

      expect(DeficiencyReport.assigned_to_officer(officer)).to be_empty
    end

    it "returns nothing without an officer" do
      create(:deficiency_report, responsible: officer)

      expect(DeficiencyReport.assigned_to_officer(nil)).to be_empty
    end
  end

  describe "#assign_default_responsible" do
    let(:category_responsible) { create(:deficiency_report_officer_group) }
    let(:category) { create(:deficiency_report_category, default_responsible: category_responsible) }

    it "uses the category's default responsible" do
      report = create(:deficiency_report, category: category)

      report.assign_default_responsible

      expect(report.reload.responsible).to eq(category_responsible)
      expect(report.assigned_at).to be_present
    end

    # A subcategory is the more specific statement of who owns this kind of report, so it wins over
    # the category it hangs under.
    it "prefers the subcategory's default responsible over the category's" do
      subcategory_responsible = create(:deficiency_report_officer_group)
      subcategory = create(:deficiency_report_subcategory, category: category,
                           default_responsible: subcategory_responsible)
      report = create(:deficiency_report, category: category, subcategory: subcategory)

      report.assign_default_responsible

      expect(report.reload.responsible).to eq(subcategory_responsible)
    end

    it "prefers the district's default responsible over both" do
      district_responsible = create(:deficiency_report_officer_group)
      district = RegisteredAddress::District.create!(
        name: "District 1", default_deficiency_report_responsible: district_responsible
      )
      subcategory = create(:deficiency_report_subcategory, category: category,
                           default_responsible: create(:deficiency_report_officer_group))
      report = create(:deficiency_report, category: category, subcategory: subcategory)
      # MapLocation recomputes the district from geometry in after_save, so the column has to be
      # written past the callbacks — there are no district polygons in the test database.
      report.map_location.update_column(:registered_address_district_id, district.id)

      report.reload.assign_default_responsible

      expect(report.reload.responsible).to eq(district_responsible)
    end

    it "leaves the report unassigned when nothing carries a default" do
      report = create(:deficiency_report)

      report.assign_default_responsible

      expect(report.reload.responsible).to be_nil
      expect(report.assigned_at).to be_nil
    end
  end

  describe "public visibility" do
    describe "#publicly_visible?" do
      context "while admin acceptance is not required" do
        before { set_setting("deficiency_reports.admin_acceptance_required", false) }

        it "is true for a report nobody accepted" do
          expect(create(:deficiency_report).publicly_visible?).to be(true)
        end

        it "is false once the report is hidden" do
          report = create(:deficiency_report)
          report.hide

          expect(report.publicly_visible?).to be(false)
        end
      end

      context "while admin acceptance is required" do
        before { set_setting("deficiency_reports.admin_acceptance_required", true) }

        it "is false for a pending report" do
          expect(create(:deficiency_report).publicly_visible?).to be(false)
        end

        it "is true for an accepted report" do
          expect(create(:deficiency_report, admin_accepted: true).publicly_visible?).to be(true)
        end

        it "is false for an accepted report that was hidden afterwards" do
          report = create(:deficiency_report, admin_accepted: true)
          report.hide

          expect(report.publicly_visible?).to be(false)
        end
      end
    end

    describe ".admin_accepted" do
      let!(:pending)  { create(:deficiency_report) }
      let!(:accepted) { create(:deficiency_report, admin_accepted: true) }

      it "returns every report while acceptance is not required" do
        set_setting("deficiency_reports.admin_acceptance_required", false)

        expect(DeficiencyReport.admin_accepted).to include(pending, accepted)
      end

      it "returns only accepted reports once acceptance is required" do
        set_setting("deficiency_reports.admin_acceptance_required", true)

        expect(DeficiencyReport.admin_accepted).to include(accepted)
        expect(DeficiencyReport.admin_accepted).not_to include(pending)
      end

      # The scope is what the public index narrows with, and it is chainable either way round.
      it "combines with another scope in both directions" do
        set_setting("deficiency_reports.admin_acceptance_required", true)

        expect(DeficiencyReport.admin_accepted.not_archived).to eq([accepted])
        expect(DeficiencyReport.not_archived.admin_accepted).to eq([accepted])
      end
    end

    describe "hiding" do
      it "takes the report out of the default scope for everybody" do
        report = create(:deficiency_report)

        report.hide

        expect(DeficiencyReport.all).not_to include(report)
        expect(DeficiencyReport.with_hidden).to include(report)
        expect(DeficiencyReport.only_hidden).to include(report)
      end
    end
  end

  describe ".search" do
    it "finds a report by its official answer and by the name it was filed on behalf of" do
      report = create(:deficiency_report, :on_behalf_of, official_answer: "Der Gehweg wird repariert")
      create(:deficiency_report)

      expect(DeficiencyReport.search("Mustermann")).to eq [report]
      expect(DeficiencyReport.search("repariert")).to eq [report]
    end
  end

  describe ".address_search" do
    it "still finds a report by a similar address" do
      report = create(:deficiency_report)
      report.map_location.update_column(:approximated_address, "Hauptstraße 1, 49074 Osnabrück")
      create(:deficiency_report)

      expect(DeficiencyReport.address_search("Hauptstrasse 1")).to eq [report]
    end
  end
end
