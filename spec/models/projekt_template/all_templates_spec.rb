require "rails_helper"

# What has to hold for every template that ships with the application, so a new
# one only needs a spec of its own for what is special about it.
describe "Projekt templates" do
  templates = ProjektTemplate.all

  def draft(template, starts_on: template.reference_period.begin, ends_on: template.reference_period.end,
            placeholders: values_for(template), **state)
    ProjektTemplate::Draft.new(
      template: template,
      state: {
        "starts_on" => starts_on.iso8601, "ends_on" => ends_on.iso8601, "placeholders" => placeholders
      }.merge(state.transform_keys(&:to_s))
    )
  end

  def values_for(template)
    template.fields.select(&:required).to_h do |field|
      [field.placeholder, field.amount ? "50.000" : "Muster & Co"]
    end
  end

  def bodies(draft)
    draft.bundle["content_blocks"].map { |block| block.dig("translations", "de", "body") }
  end

  def import(draft)
    projekt = create(:projekt, author: create(:administrator).user, activated: false)
    result = Projekts::CrossInstanceImport::ImportService.call(
      bundle: JSON.parse(draft.bundle.to_json), target: projekt
    )
    raise result.error if !result.success?

    projekt.reload
  end

  around { |example| I18n.with_locale(:de) { example.run } }

  it "has a title of its own for each of them" do
    expect(templates.map(&:title).uniq.size).to eq ProjektTemplate::DIRECTORY.children.size
  end

  templates.each do |template|
    context template.key do
      it "becomes a projekt with every phase, linked from its page" do
        projekt = import(draft(template))
        linked_ids = SiteCustomization::ContentBlock.where(projekt_id: projekt.id).map(&:body).join
          .scan(/projekt_phase_id=(\d+)/).flatten.map(&:to_i).uniq

        expect(projekt.projekt_phases.order(:given_order).map(&:type)).to eq template.phases.pluck("type")
        expect(projekt.projekt_phases.ids).to include(*linked_ids)
        expect(linked_ids.size).to eq template.phases.count { |phase| phase["key"] != "timeline" }
      end

      it "leaves no mark behind and names only placeholders that can be filled in" do
        json = draft(template).bundle.to_json
        texts = ProjektTemplate::Texts.new(template: template).all.values

        expect(json.include?("{{") || json.include?("data-template-phase")).to be false
        expect(texts.grep(/\(\(|\)\)|\*\*/)).to be_empty
        expect(texts.join(" ").gsub(ProjektTemplate::Marks::PLACEHOLDER, "")).not_to match(/[\[\]]/)
        expect(template.placeholder_names).to include(*template.fields.map(&:placeholder))
      end

      it "names only phases it has" do
        keys = template.phases.pluck("key")
        named = template.content_blocks.values.join
          .scan(/data-template-phase="([^"]*)"/).flatten.flat_map(&:split)
        listed = template.phases.flat_map { |phase| phase["milestones"].to_a }.flat_map do |milestone|
          parts = milestone["text"].is_a?(Array) ? milestone["text"].pluck("phase") : []
          [*parts, milestone["with_start_of"], milestone["not_before_end_of"]].compact
        end

        expect(keys).to include(*(named + listed.map { |id| id.split(".").first }).uniq)
      end

      it "keeps its own dates inside its period and in order" do
        schedule = draft(template).schedule
        period = template.reference_period

        template.phases.each do |phase|
          dates = schedule.phase_period(phase["key"])
          expect(period).to cover(dates) if dates

          phase["events"].to_a.each do |event|
            expect(period).to cover(Date.iso8601(event["date"]))
            expect(Date.iso8601(event["date"])).not_to be_on_weekend
          end
          milestones = phase["milestones"].to_a.each_index.map do |index|
            schedule.milestone_date(phase["key"], index + 1)
          end
          expect(milestones).to eq milestones.sort
        end
        expect(schedule.too_short_phases).to be_empty
      end

      it "can do without any of its phases" do
        (template.phases.pluck("key") - ["timeline"]).each do |key|
          shortened = draft(template, removed_phases: [key])
          phase_id = template.phase_id(key)

          expect(shortened.bundle.to_json.include?("{{")).to be false
          expect(bodies(shortened).grep(/projekt_phase_id=#{phase_id}#/)).to be_empty
          expect(bodies(shortened).join.scan(%r{<(ul|ol|p|h\d|li)[^>]*>\s*</\1>})).to be_empty
        end
      end

      it "is built for a short period too" do
        first_day = Date.new(2027, 3, 1)

        [35, 60, 700].each do |days|
          projekt = import(draft(template, starts_on: first_day, ends_on: first_day + days))

          expect(projekt.projekt_phases.count).to eq template.phases.size
        end
      end
    end
  end
end
