require "rails_helper"

describe "Phase links in a copied projekt" do
  let(:author) { create(:administrator).user }
  let(:source) { create(:projekt, name: "Radweg Nord") }
  let!(:survey) { create(:voting_phase, projekt: source) }
  let!(:ideas) { create(:proposal_phase, projekt: source) }
  let(:other_phase) { create(:proposal_phase, projekt: create(:projekt, name: "Stadtpark")) }
  let(:own_host) { URI.parse(Setting["url"]).host }

  def link(href)
    %(<p><a class="button" href="#{href}">Mitmachen</a></p>)
  end

  def add_block(*hrefs)
    create(:site_customization_content_block, projekt: source, body: hrefs.map { |href| link(href) }.join)
  end

  def hrefs(html)
    Nokogiri::HTML::DocumentFragment.parse(html).css("a").map { |element| element["href"] }
  end

  def block_hrefs(projekt)
    SiteCustomization::ContentBlock.where(projekt_id: projekt.id).order(:position).flat_map { |block| hrefs(block.body) }
  end

  def phase_of(projekt, type)
    projekt.projekt_phases.reload.find_by!(type: type)
  end

  def copied_survey(projekt)
    phase_of(projekt, "ProjektPhase::VotingPhase")
  end

  def copied_ideas(projekt)
    phase_of(projekt, "ProjektPhase::ProposalPhase")
  end

  def copy_here
    copy = Projekt.create!(name: "Radweg Süd", author: author, activated: false)
    result = Projekts::CopyService.call(source: source, copy: copy)
    raise result.error if !result.success?

    copy.reload
  end

  def import(source_url:)
    bundle = JSON.parse(Projekts::SerializeForExport.call(source: source).to_json)
    target = Projekt.create!(name: "Import", author: author, activated: false)
    result = Projekts::CrossInstanceImport::ImportService.call(
      bundle: bundle, target: target, source_url: source_url
    )
    raise result.error if !result.success?

    target.reload
  end

  describe "copied within one instance" do
    it "opens the copy's phases and leaves the original as it was" do
      block = add_block("?projekt_phase_id=#{survey.id}#projekt-footer",
                        "/#{source.page.slug}?projekt_phase_id=#{ideas.id}&amp;order=newest#projekt-footer")
      original_body = block.body

      copy = copy_here

      expect(block_hrefs(copy)).to eq [
        "?projekt_phase_id=#{copied_survey(copy).id}#projekt-footer",
        "/#{copy.page.slug}?projekt_phase_id=#{copied_ideas(copy).id}&order=newest#projekt-footer"
      ]
      expect(block.reload.body).to eq original_body
    end

    it "follows links written with the full address of the original" do
      add_block("#{source.page.full_url}?projekt_phase_id=#{survey.id}#projekt-footer")

      copy = copy_here

      expect(block_hrefs(copy)).to eq [
        "#{copy.page.full_url}?projekt_phase_id=#{copied_survey(copy).id}#projekt-footer"
      ]
    end

    it "follows links that open a form of the phase" do
      add_block("/proposals/new?origin=projekt&amp;projekt_phase_id=#{ideas.id}")

      copy = copy_here

      expect(block_hrefs(copy)).to eq [
        "/proposals/new?origin=projekt&projekt_phase_id=#{copied_ideas(copy).id}"
      ]
    end

    it "keeps links to other projekts, other pages and other websites" do
      untouched = [
        "/#{other_phase.projekt.page.slug}?projekt_phase_id=#{other_phase.id}#projekt-footer",
        "https://example.org/#{source.page.slug}?projekt_phase_id=#{survey.id}",
        "/impressum",
        "https://example.org/waerme",
        "#top"
      ]
      add_block(*untouched)

      expect(block_hrefs(copy_here)).to eq untouched
    end

    it "does not take an id that only starts like one of the phases" do
      add_block("?projekt_phase_id=#{survey.id}99")

      expect(block_hrefs(copy_here)).to eq ["?projekt_phase_id=#{survey.id}99"]
    end

    it "covers every translation of a block" do
      block = add_block("?projekt_phase_id=#{survey.id}")
      Globalize.with_locale(:de) { block.update!(body: link("?projekt_phase_id=#{ideas.id}")) }

      copy = copy_here
      copied_block = SiteCustomization::ContentBlock.find_by!(projekt_id: copy.id)

      expect(copied_block.translations.flat_map { |translation| hrefs(translation.body) }).to match_array [
        "?projekt_phase_id=#{copied_survey(copy).id}",
        "?projekt_phase_id=#{copied_ideas(copy).id}"
      ]
    end

    it "covers the page text and the texts shown inside a phase" do
      href = "?projekt_phase_id=#{survey.id}#projekt-footer"
      source.page.update!(content: link(href))
      ideas.update!(description: link(href), welcome_text_in_show: link(href))
      event_phase = create(:projekt_phase, type: "ProjektPhase::EventPhase", projekt: source)
      create(:projekt_event, projekt_phase: event_phase, weblink: "#{source.page.full_url}#{href}")

      copy = copy_here
      new_href = "?projekt_phase_id=#{copied_survey(copy).id}#projekt-footer"
      copied_event = ProjektEvent.find_by!(projekt_phase: phase_of(copy, "ProjektPhase::EventPhase"))

      expect(hrefs(copy.page.content)).to eq [new_href]
      expect(hrefs(copied_ideas(copy).description)).to eq [new_href]
      expect(hrefs(copied_ideas(copy).welcome_text_in_show)).to eq [new_href]
      expect(copied_event.weblink).to eq "#{copy.page.full_url}#{new_href}"
    end

    it "rewrites the phase of an embedded map next to a phase link" do
      create(:site_customization_content_block, projekt: source, body: <<~HTML)
        <div class="js-projekt-map-embed" data-map-phase-id="#{ideas.id}"></div>
        #{link("?projekt_phase_id=#{ideas.id}")}
      HTML

      copy = copy_here
      body = SiteCustomization::ContentBlock.find_by!(projekt_id: copy.id).body

      expect(body).to include(%(data-map-phase-id="#{copied_ideas(copy).id}"))
      expect(hrefs(body)).to eq ["?projekt_phase_id=#{copied_ideas(copy).id}"]
    end
  end

  describe "copied from another instance" do
    let(:source_url) { "https://beteiligung.example.org/#{source.page.slug}" }

    it "opens the copy's phases" do
      add_block("?projekt_phase_id=#{survey.id}#projekt-footer",
                "/#{source.page.slug}?projekt_phase_id=#{ideas.id}#projekt-footer")

      copy = import(source_url: source_url)

      expect(block_hrefs(copy)).to eq [
        "?projekt_phase_id=#{copied_survey(copy).id}#projekt-footer",
        "/#{copy.page.slug}?projekt_phase_id=#{copied_ideas(copy).id}#projekt-footer"
      ]
    end

    it "brings links with the full address of the original over to this instance" do
      add_block("#{source_url}?projekt_phase_id=#{survey.id}#projekt-footer")

      copy = import(source_url: source_url)

      expect(block_hrefs(copy)).to eq [
        "#{copy.page.full_url}?projekt_phase_id=#{copied_survey(copy).id}#projekt-footer"
      ]
    end

    it "keeps a link to this instance, whose phase only happens to carry the same number" do
      own_address = "https://#{own_host}/anderes-projekt?projekt_phase_id=#{survey.id}"
      add_block(own_address)

      expect(block_hrefs(import(source_url: source_url))).to eq [own_address]
    end
  end
end
