require "rails_helper"

describe "German sort labels" do
  def labels(namespace, orders)
    I18n.with_locale(:de) { orders.map { |order| I18n.t("#{namespace}.orders.#{order}") } }
  end

  it "names what the proposal list is sorted by" do
    expect(labels("proposals.index", Proposal.proposals_orders)).to eq(
      ["Im Trend", "Neueste zuerst", "Alphabetisch", "Meiste Unterstützung", "Zufällig"]
    )
  end

  it "names what the debate list is sorted by" do
    expect(labels("debates.index", Debate.debates_orders)).to eq(
      ["Im Trend", "Neueste zuerst", "Alphabetisch", "Meiste Bewertungen", "Zufällig"]
    )
  end

  it "names what the deficiency report list is sorted by" do
    expect(labels("custom.deficiency_reports.index", %w[hot_score newest most_commented])).to eq(
      ["Im Trend", "Neueste zuerst", "Meiste Kommentare"]
    )
  end

  it "names what the budget investment list is sorted by" do
    expect(labels("budgets.investments.index", Budget::Investment::DEFAULT_ORDERS)).to eq(
      ["Zufällig", "Meiste Unterstützung", "Meiste Stimmen", "Neueste zuerst", "Meiste Kommentare"]
    )
  end

  it "uses no misleading or inconsistent sort label in German locale files" do
    outdated = ["Am meisten gewählt", "Aktivste", "Aktuelles Ranking", "Aktuelle Stimmenverteilung",
                "Am meisten kommentiert", "Meist kommentiert", "Meist unterstützt", "Neuste"]

    collect = lambda do |node, path, found|
      case node
      when Hash then node.each { |key, value| collect.call(value, path + [key.to_s], found) }
      when String
        sort_key = path.include?("orders") || path.include?("default_order_options")
        found << "#{path.join(".")}: #{node}" if sort_key && outdated.include?(node)
      end
      found
    end

    files = Rails.root.glob("config/locales/{custom,custom_updates,kern}/**/*.yml").sort
    offenders = files.flat_map do |file|
      data = YAML.load_file(file, aliases: true, permitted_classes: [Symbol])
      next [] unless data.is_a?(Hash) && data.key?("de")

      collect.call(data["de"], ["de"], []).map { |entry| "#{file.relative_path_from(Rails.root)} #{entry}" }
    end

    expect(offenders).to be_empty, "Outdated sort labels:\n#{offenders.join("\n")}"
  end
end
