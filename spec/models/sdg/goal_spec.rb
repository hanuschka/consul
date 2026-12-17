require "rails_helper"

describe SDG::Goal do
  def upload(content, content_type)
    { io: StringIO.new(content), filename: "icon", content_type: content_type }
  end

  describe "the UN goals" do
    it "stay valid without a short code, a title or an icon of their own" do
      expect(SDG::Goal[11]).to be_valid
      expect(SDG::Goal[11].update(updated_at: Time.current)).to be true
    end

    it "keep their number and their translated title" do
      goal = SDG::Goal[11]

      expect(goal.display_code).to eq "11"
      expect(goal.title).to eq I18n.t("sdg.goals.goal_11.title")
      expect(goal.code_and_title).to eq "11. #{goal.title}"
    end

    it "cannot be extended by a goal 18" do
      expect(SDG::Goal.new(code: 18)).not_to be_valid
    end
  end

  describe "an own goal" do
    it "gets a number above the UN goals and the last place" do
      first = create(:own_sdg_goal)
      second = create(:own_sdg_goal)

      expect(first.code).to be > 100
      expect(second.code).to be > first.code
      expect([first.place, second.place]).to eq [1, 2]
    end

    it "never takes over the number of a deleted goal" do
      deleted = create(:own_sdg_goal).tap(&:destroy!)

      expect(create(:own_sdg_goal).code).not_to eq deleted.code
    end

    it "reads as short code and title" do
      goal = create(:own_sdg_goal, short_code: " Ö1 ", own_title: "Klima")

      expect(goal.display_code).to eq "Ö1"
      expect(goal.code_and_title).to eq "Ö1 Klima"
    end

    it "needs short code, title and icon" do
      goal = SDG::Goal.new(own: true)

      expect(goal).not_to be_valid
      expect(goal.errors.attribute_names).to contain_exactly(:short_code, :own_title, :icon)
    end

    it "cannot lose its title later" do
      goal = create(:own_sdg_goal)

      expect(goal.update(own_title: "")).to be false
    end

    it "rejects a short code that is taken, in any case" do
      create(:own_sdg_goal, short_code: "Ö1")
      duplicate = build(:own_sdg_goal, short_code: "ö1")

      expect(duplicate).not_to be_valid
      expect(duplicate.errors).to be_added(:short_code, :taken, value: "ö1")
    end

    it "rejects a short code the code lists could not be split by" do
      ["A,1", "A.1", "A 1", "ABCDEFGHIJK"].each do |short_code|
        expect(build(:own_sdg_goal, short_code: short_code)).not_to be_valid, short_code
      end
    end

    it "rejects an icon that is no PNG or JPEG" do
      svg = "<svg xmlns='http://www.w3.org/2000/svg'></svg>"
      goal = build(:own_sdg_goal, icon: upload(svg, "image/svg+xml"))

      expect(goal).not_to be_valid
      expect(goal.errors).to be_added(:icon, :invalid_content_type)
    end

    it "rejects an icon over 1 MB" do
      png = file_fixture("clippy.png").binread
      goal = build(:own_sdg_goal, icon: upload(png + ("0" * 1.megabyte), "image/png"))

      expect(goal).not_to be_valid
      expect(goal.errors).to be_added(:icon, :too_large)
    end
  end

  describe ".active" do
    let!(:own_goal) { create(:own_sdg_goal) }

    it "is the UN list until the municipality switches" do
      expect(SDG::Goal.active.count).to eq 17
      expect(SDG::Goal.active).not_to include own_goal
    end

    it "is only the own list afterwards" do
      set_setting("sdg_own_goals.active", true)

      expect(SDG::Goal.active).to eq [own_goal]
      expect(SDG::Target.active).to be_empty
      expect(SDG::LocalTarget.active).to be_empty
    end
  end

  describe "#move_to" do
    let!(:goals) { Array.new(3) { create(:own_sdg_goal) } }

    def order
      SDG::Goal.own.sorted.map { |goal| goals.index(goal) }
    end

    it "moves a goal up and down" do
      goals[2].move_to(1)
      expect(order).to eq [2, 0, 1]

      goals[2].move_to(2)
      expect(order).to eq [0, 2, 1]
    end

    it "keeps a place outside the list inside it" do
      goals[0].move_to(99)
      expect(order).to eq [1, 2, 0]

      goals[0].move_to(-3)
      expect(order).to eq [0, 1, 2]
    end
  end

  describe ".order_records" do
    it "does not touch the UN goals" do
      un_goal = SDG::Goal[1]

      expect { SDG::Goal.order_records([un_goal.id]) }.to raise_error(ActiveRecord::RecordNotFound)
      expect(un_goal.reload.position).to eq 0
    end
  end
end
