require "rails_helper"

describe "Archive PDF of a project in /adm" do
  let(:projekt) do
    create(:projekt, name: "Umbau Marktplatz", new_content_block_mode: true).tap do |record|
      record.page.update!(title: "Umbau Marktplatz", subtitle: "Mehr Platz", status: "published")
    end
  end
  let(:admin) { create(:administrator).user }
  let(:printed) { {} }

  # What Chrome would print: the document with the options of its header and footer.
  def capture_document
    allow(Grover).to receive(:new) do |html, **options|
      printed.merge!(html: html, options: options)
      instance_double(Grover, to_pdf: "%PDF-1.4")
    end
  end

  def document
    Nokogiri::HTML(printed[:html])
  end

  def text
    document.at_css("body").text.squish
  end

  def canonical_locale
    SiteCustomization::ContentBlock.canonical_locale
  end

  def add_block(body, **options)
    create(:site_customization_content_block,
           name: "custom", locale: canonical_locale, key: "block_#{SecureRandom.hex(4)}", projekt_id: projekt.id,
           position: projekt.content_blocks.count + 1, body: body, **options)
  end

  def set_custom_block(key, body, **options)
    block = SiteCustomization::ContentBlock.find_or_initialize_by(name: "custom", locale: canonical_locale, key: key)
    block.update!(body: body, **options)
  end

  def download(target = projekt)
    get archive_pdf_adm_projekts_projekt_path(target, locale: "de")
  end

  context "as an administrator" do
    before { login_as(admin) }

    it "prints a real PDF and sends it as a download" do
      add_block("<h2>Worum geht es?</h2>")

      travel_to(Time.zone.local(2027, 1, 15, 9, 5)) { download }

      expect(response).to have_http_status(:ok)
      expect(response.media_type).to eq "application/pdf"
      expect(response.body).to start_with "%PDF"
      expect(response.headers["Content-Disposition"])
        .to include("attachment", "archiv-umbau-marktplatz-20270115-0905.pdf")
    end

    it "answers 503 when Chrome cannot print" do
      allow(Grover).to receive(:new).and_raise(Grover::JavaScript::Error, "Chrome missing")

      download

      expect(response).to have_http_status(:service_unavailable)
      expect(response.parsed_body).to eq("error" => "renderer_unavailable")
    end

    context "with the document captured" do
      before { capture_document }

      it "names project, address, time and page number on every page" do
        travel_to(Time.zone.local(2027, 1, 15, 9, 5)) { download }

        options = printed[:options]
        expect(options[:display_header_footer]).to be true
        expect(options[:header_template]).to include("Umbau Marktplatz", "15.01.2027, 09:05 Uhr")
        expect(options[:footer_template])
          .to include(page_url(projekt.page.slug), 'class="pageNumber"', 'class="totalPages"')
      end

      it "shows all visible phases one after the other, whatever phase is active" do
        phases = [
          ["Ideen sammeln", 3.months.ago, 2.months.ago],
          ["Abstimmen", 1.week.ago, 1.week.from_now],
          ["Ergebnis", 2.months.from_now, 3.months.from_now]
        ].map do |name, from, to|
          create(:comment_phase, projekt: projekt, active: true, phase_tab_name: name, start_date: from, end_date: to)
        end
        phases.each { |phase| set_custom_block("projekt_footer_tab_explainer_#{phase.id}", "<p>Text #{phase.id}</p>") }

        download

        expect(document.css(".archive-phase h2").map(&:text)).to eq ["Ideen sammeln", "Abstimmen", "Ergebnis"]
        phases.each { |phase| expect(text).to include("Text #{phase.id}") }
      end

      it "leaves out a hidden phase" do
        phase = create(:comment_phase, projekt: projekt, active: false, phase_tab_name: "Interne Phase")
        set_custom_block("projekt_footer_tab_explainer_#{phase.id}", "<p>Noch geheim</p>")

        download

        expect(text).not_to include("Interne Phase")
        expect(text).not_to include("Noch geheim")
      end

      it "leaves out hidden content blocks, in the description and in a phase" do
        phase = create(:comment_phase, projekt: projekt, active: true)
        add_block("<p>Sichtbarer Text</p>")
        add_block("<p>Versteckter Text</p>", visible: false)
        add_block("<p>Kommt erst morgen</p>", visible_from: 1.day.from_now)
        set_custom_block("projekt_footer_tab_explainer_#{phase.id}", "<p>Versteckte Einleitung</p>", visible: false)

        download

        expect(text).to include("Sichtbarer Text")
        expect(text).not_to match(/Versteckt|Kommt erst morgen/)
      end

      it "opens accordions" do
        add_block(<<~HTML)
          <ul class="accordion" data-accordion>
            <li class="accordion-item" data-accordion-item>
              <a href="#" class="accordion-title">Wer darf mitmachen?</a>
              <div class="accordion-content" data-tab-content style="display: none"><p>Alle ab 14 Jahren.</p></div>
            </li>
          </ul>
        HTML

        download

        answer = document.at_css(".accordion-content")
        expect(answer.text).to include("Alle ab 14 Jahren.")
        expect(answer["class"]).to include("archive-expanded")
        expect(answer["style"].to_s).not_to include("none")
      end

      it "contains the project information of the sidebar" do
        set_custom_block("projekt_sidebar_#{projekt.id}", "<p>Kontakt: Planungsamt</p>")

        download

        expect(text).to include("Kontakt: Planungsamt")
      end

      it "contains no contributions" do
        phase = create(:proposal_phase, projekt: projekt, active: true, phase_tab_name: "Ideen")
        proposal = create(:proposal, projekt_phase: phase, title: "Mehr Bänke am Brunnen")
        create(:comment, commentable: proposal, body: "Gute Idee")

        download

        expect(text).to include("Ideen")
        expect(text).not_to match(/Mehr Bänke|Gute Idee/)
      end

      it "says when the project is not published" do
        projekt.update!(activated: false)

        download

        expect(text).to include("nicht veröffentlicht")
      end

      it "does not say so for a published project" do
        download

        expect(text).not_to include("nicht veröffentlicht")
      end

      it "prints the description of a project with the old page editor" do
        projekt.update!(new_content_block_mode: false)
        projekt.page.update!(content: "<p>Alte Beschreibung</p>")

        download

        expect(text).to include("Alte Beschreibung")
      end

      it "escapes the title in header and document" do
        projekt.page.update!(title: "Platz & Park")

        download

        expect(printed[:options][:header_template]).to include("Platz &amp; Park")
        expect(document.at_css("h1").text).to eq "Platz & Park"
      end
    end

    context "with what the municipality entered in a phase" do
      before { capture_document }

      it "lists the questions of a poll with their answers, without votes" do
        phase = create(:voting_phase, projekt: projekt, active: true)
        poll = create(:poll, projekt_phase: phase)
        question = create(:poll_question, poll: poll, title: "Welche Variante?",
                                          votation_type: VotationType.new(vote_type: :multiple, max_votes: 2))
        create(:poll_question_answer, question: question, title: "Variante A")
        create(:poll_question_answer, question: question, title: "Andere", open_answer: true)

        download

        expect(text).to include("Welche Variante?", "Mehrere Antworten möglich, höchstens 2", "Variante A",
                                "Andere (mit Freitext)")
      end

      it "prints a matrix as a table" do
        poll = create(:poll, projekt_phase: create(:voting_phase, projekt: projekt, active: true))
        matrix = create(:poll_question, :matrix, poll: poll, title: "Wie wichtig?",
                                                 votation_type: VotationType.new(vote_type: :matrix, max_votes: 1))
        Polls::MatrixBuilder.new(matrix, rows: "Sauberkeit\nSicherheit", answers: "wichtig\negal",
                                         vote_type: "unique").call

        download

        expect(document.css(".archive-table thead th").map(&:text)).to eq %w[wichtig egal]
        expect(document.css(".archive-table tbody th").map(&:text)).to eq %w[Sauberkeit Sicherheit]
      end

      it "lists the fields of a form" do
        phase = create(:formular_phase, projekt: projekt, active: true)
        FormularField.create!(formular: phase.reload.formular, name: "Uhrzeit", kind: "dropdown", required: true,
                              given_order: 1, choices_text: "10 Uhr\n14 Uhr")

        download

        expect(text).to include("Uhrzeit (Pflichtfeld)", "Eine Auswahl möglich", "10 Uhr", "14 Uhr")
      end

      it "lists appointments" do
        phase = create(:projekt_phase, type: "ProjektPhase::EventPhase", projekt: projekt, active: true)
        create(:projekt_event, projekt_phase: ProjektPhase.find(phase.id), title: "Rundgang", location: "Brunnen",
                               datetime: Time.zone.local(2027, 1, 20, 17), end_datetime: Time.zone.local(2027, 1, 20, 19))

        download

        expect(text).to include("Rundgang", "20.01.2027, 17:00 bis 19:00 Uhr", "Brunnen")
      end

      it "lists places of the administration, not those of citizens" do
        phase = create(:point_of_interest_phase, projekt: projekt, active: true)
        phase.projekt_point_of_interest_pins.create!(title: "Spielplatz Nord", created_by_staff: true, author: admin)
        phase.projekt_point_of_interest_pins.create!(title: "Meine Lieblingsbank", created_by_staff: false,
                                                     author: create(:user))

        download

        expect(text).to include("Spielplatz Nord")
        expect(text).not_to include("Meine Lieblingsbank")
      end

      it "prints every kind of phase" do
        ProjektPhase::PROJEKT_PHASES_TYPES.each do |type|
          options = type.end_with?("MitmachboxPhase") ? { mitmachbox_survey_id: 7 } : {}
          type.constantize.create!(projekt: projekt, active: true, **options)
        end
        allow(Mitmachbox::PublicSurveyService).to receive(:call).and_return(
          "questions" => [{ "prompt" => "Wie zufrieden?", "options" => [{ "label" => "sehr" }] }]
        )

        download

        expect(response).to have_http_status(:ok)
        expect(document.css(".archive-phase").size).to eq projekt.projekt_phases.active.frontend_visible.count
        expect(text).to include("Wie zufrieden?", "sehr")
        expect(printed[:html]).not_to match(/translation missing|translation_missing/i)
      end
    end
  end

  context "with the rights of a project manager" do
    let(:manager) { create(:projekt_manager) }

    before { capture_document }

    def assign(*permissions)
      create(:projekt_manager_assignment, projekt_manager: manager, projekt: projekt, permissions: permissions)
      login_as(manager.user)
    end

    it "lets a manager of the project download it" do
      assign("manage")

      download

      expect(response).to have_http_status(:ok)
      expect(printed[:html]).to include("Umbau Marktplatz")
    end

    it "refuses someone who only looks after contributions" do
      assign("moderate", "approve")

      download

      expect(response).to redirect_to(root_path)
      expect(printed).to be_empty
    end

    it "refuses the manager of another project" do
      create(:projekt_manager_assignment, projekt_manager: manager, projekt: create(:projekt), permissions: ["manage"])
      login_as(manager.user)

      download

      expect(response).not_to have_http_status(:ok)
      expect(printed).to be_empty
    end
  end

  it "is out of reach for citizens and visitors" do
    capture_document

    download
    expect(response).not_to have_http_status(:ok)

    login_as(create(:user))
    download
    expect(response).not_to have_http_status(:ok)
    expect(printed).to be_empty
  end

  describe "the buttons" do
    let(:link) { %(href="#{archive_pdf_adm_projekts_projekt_path(projekt)}) }

    it "stand in the list and on the details page for a manager" do
      login_as(admin)
      projekt

      get adm_projekts_projekts_list_path(locale: "de")
      expect(response.body).to include(link, "Archiv-PDF herunterladen", 'id="archive-pdf-dialog"')

      get details_adm_projekts_projekt_path(projekt, locale: "de")
      expect(response.body).to include(link, "Archiv-PDF herunterladen", 'id="archive-pdf-dialog"')
    end

    it "are missing for someone who only looks after contributions" do
      manager = create(:projekt_manager)
      create(:projekt_manager_assignment, projekt_manager: manager, projekt: projekt, permissions: ["moderate"])
      login_as(manager.user)

      get adm_projekts_projekts_list_path

      expect(response.body).to include(projekt.title)
      expect(response.body).not_to include(link)
    end
  end
end
