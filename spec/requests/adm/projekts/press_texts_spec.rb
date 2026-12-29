require "rails_helper"

# The AI texts of the tab „Presse & Veröffentlichung“: only with Consul AI.
describe "Project tab Presse & Veröffentlichung, AI texts", type: :request do
  let(:admin) { create(:administrator).user.tap { |user| user.update_column(:locale, "de") } }
  let(:projekt) { create(:projekt) }
  let(:tab_path) { press_adm_projekts_projekt_path(projekt) }
  let(:ai_available) { true }
  let!(:evaluation) do
    projekt.create_projekt_evaluation!(
      status: :completed, generated_at: Time.current, data: { "totals" => { "total_participants" => 12 } }
    )
  end
  let!(:phase) do
    phase = create(:proposal_phase, projekt: projekt, active: true, given_order: 1, phase_tab_name: "Ideen",
                                    start_date: Date.new(2026, 10, 12), end_date: Date.new(2026, 11, 2))
    evaluation.projekt_phase_evaluations.create!(
      projekt_phase: phase, status: :completed,
      data: { "phase_id" => phase.id, "phase_type" => phase.type, "phase_title" => phase.title,
              "stats" => { "proposals_count" => 57 } }
    )
    phase
  end

  before do
    allow_any_instance_of(ActionView::Base).to receive(:stylesheet_link_tag).and_return("".html_safe)
    allow_any_instance_of(ActionView::Base).to receive(:javascript_include_tag).and_return("".html_safe)
    allow(Mitmachbox).to receive(:configured?).and_return(false)
    allow(Ai::Settings).to receive(:ai_available?).and_return(ai_available)
    set_setting("org_name", "Stadt Beispiel")
    set_setting("url", "https://beteiligung.example")
    projekt.page.update!(title: "Neue Bibliothek", slug: "neue-bibliothek")
    login_as(admin)
  end

  def page
    Capybara.string(response.body)
  end

  def content
    Press::Content.new(projekt)
  end

  def draft_path(kind, **params)
    press_text_draft_adm_projekts_projekt_path(projekt, kind: kind, **params)
  end

  def status_path(kind)
    press_text_status_adm_projekts_projekt_path(projekt, kind: kind)
  end

  def edit_path(kind)
    update_press_text_adm_projekts_projekt_path(projekt, kind: kind)
  end

  def docx_path(kind)
    press_text_docx_adm_projekts_projekt_path(projekt, kind: kind)
  end

  def store(kind, text, edited: false, unverified: [], facts: nil)
    content.start_text!(kind, "run-s")
    content.finish_text!(kind, "run-s", "text" => text, "generated_at" => Time.current.iso8601, "model" => "m",
                                        "unverified" => unverified, "facts" => facts)
    content.save_text!(kind, text, unverified: unverified) if edited
  end

  def t_de(key, **options)
    I18n.t("adm.projekts.projekts.press.texts.#{key}", locale: :de, **options)
  end

  describe "without Consul AI" do
    let(:ai_available) { false }

    it "does not render the texts section" do
      get tab_path

      expect(response).to have_http_status(:ok)
      expect(page).not_to have_css("#press-texts")
      expect(page).not_to have_text(t_de("hint"))
      expect(page).not_to have_css("[data-press-text]")
    end

    it "answers 404 to every action that drafts, polls or edits and starts nothing" do
      store("press_release", "Text vorhanden")

      post draft_path("press_release")
      expect(response).to have_http_status(:not_found)

      get status_path("press_release")
      expect(response).to have_http_status(:not_found)

      patch edit_path("press_release"), params: { text: "neu" }
      expect(response).to have_http_status(:not_found)

      expect(Press::DraftTextJob).not_to have_been_enqueued
      expect(content.text("press_release")).to eq "Text vorhanden"
    end

    # M5: like the press package, which still carries a stored text
    it "still sends a stored text as DOCX, and 404 without one" do
      store("press_release", "Text vorhanden")

      get docx_path("press_release")
      expect(response).to have_http_status(:ok)
      expect(response.media_type).to eq Press::Docx::CONTENT_TYPE

      get docx_path("amtsblatt")
      expect(response).to have_http_status(:not_found)

      get docx_path("flyer")
      expect(response).to have_http_status(:not_found)
    end
  end

  describe "the section" do
    it "shows a block per kind with the draft button" do
      get tab_path

      expect(page).to have_css("#press-texts h2", text: "Texte")
      expect(page).to have_text(t_de("hint"))
      { "press_release" => "Pressemitteilung", "amtsblatt" => "Text fürs Amtsblatt",
        "social_post" => "Social-Media-Post" }.each do |kind, name|
        block = page.find("[data-press-text='#{kind}']")
        expect(block).to have_css("h3", text: name)
        expect(block).to have_css("a", text: "Mit KI entwerfen")
        expect(block).to have_no_css("textarea")
      end
    end

    it "is not rendered for a project without an evaluable phase" do
      evaluation.projekt_phase_evaluations.destroy_all

      get tab_path

      expect(response).to have_http_status(:ok)
      expect(page).not_to have_css("#press-texts")
    end

    it "shows the text in a textarea with the counter, the DOCX link and a redraft button" do
      store("press_release", "Titel\n\nText <b>fett</b> mit 57 Vorschlägen")

      get tab_path

      block = page.find("[data-press-text='press_release']")
      expect(block).to have_css("a", text: "Neu entwerfen")
      expect(block).to have_css("textarea", text: "Text <b>fett</b> mit 57 Vorschlägen")
      expect(block).to have_no_css("b")
      expect(block).to have_css("[data-adm--mitmachbox-counter-target='output']", text: "42 Zeichen, vorgesehen 1.800–2.500")
      expect(block).to have_css("a[href='#{docx_path("press_release")}']", text: "Als DOCX herunterladen")
      expect(block).to have_css("button", text: "Speichern")
    end

    it "shows the limit of the social post as at most 600" do
      store("social_post", "Danke!")

      get tab_path

      expect(page.find("[data-press-text='social_post'] [data-adm--mitmachbox-counter-target='output']"))
        .to have_text("6 Zeichen, höchstens 600")
    end

    it "flags unverified numbers and length" do
      store("amtsblatt", "Text", unverified: %w[text length])

      get tab_path

      block = page.find("[data-press-text='amtsblatt']")
      expect(block).to have_css("[data-unverified='text']", text: "Zahl nicht belegt, bitte prüfen")
      expect(block).to have_css("[data-unverified='length']", text: "Länge außerhalb des vorgesehenen Bereichs, bitte prüfen")
    end

    it "shows texts.failed after a failed run" do
      content.start_text!("amtsblatt", "run-f")
      content.fail_text!("amtsblatt", "run-f")

      get tab_path

      block = page.find("[data-press-text='amtsblatt']")
      expect(block).to have_text("Der Entwurf ist nicht gelungen. Bitte später noch einmal versuchen.")
      expect(block).to have_css("a", text: "Mit KI entwerfen")
    end

    it "shows the progress while a run is going and polls its status" do
      content.start_text!("press_release", "run-r")

      get tab_path

      button = page.find("[data-press-text='press_release'] [data-controller='adm--ai-action-button']")
      expect(button["data-adm--ai-action-button-loading-value"]).to eq "true"
      expect(button["data-adm--ai-action-button-status-url-value"]).to eq status_path("press_release")
      expect(button).to have_text("Entwurf wird erstellt …")
    end

    # M8: typing in the textarea without saving must not be lost unasked
    it "asks before a redraft over any text, naming an edited one, and not without a text" do
      store("press_release", "Erster Entwurf")
      store("amtsblatt", "Bearbeitet", edited: true)

      get tab_path

      drafted = page.find("[data-press-text='press_release'] [data-controller='adm--ai-action-button']")
      edited = page.find("[data-press-text='amtsblatt'] [data-controller='adm--ai-action-button']")
      empty = page.find("[data-press-text='social_post'] [data-controller='adm--ai-action-button']")
      expect(drafted["data-adm--ai-action-button-confirm-value"]).to eq t_de("confirm_redraft")
      expect(empty["data-adm--ai-action-button-confirm-value"]).to be_blank
      expect(edited["data-adm--ai-action-button-confirm-value"]).to eq t_de("confirm_replace")
      expect(edited).to have_css("a[href='#{draft_path("amtsblatt", confirm: 1)}']")
    end

    it "escapes the text" do
      store("social_post", "</textarea><script>alert(1)</script>")

      get tab_path

      expect(response.body).not_to include("<script>alert(1)</script>")
    end
  end

  describe "drafting" do
    it "queues the job, marks the kind running with a run_id and returns to the tab" do
      expect { post draft_path("amtsblatt") }.to have_enqueued_job(Press::DraftTextJob)

      entry = content.text_entry("amtsblatt")
      expect(entry).to include("status" => "running")
      expect(entry["run_id"]).to be_present
      expect(Press::DraftTextJob).to have_been_enqueued.with(projekt.id, "amtsblatt", entry["run_id"], admin.id)
      expect(response).to redirect_to(press_adm_projekts_projekt_path(projekt, anchor: "press-texts"))
    end

    it "does not queue a second job while one is running" do
      content.start_text!("press_release", "run-1")

      expect { post draft_path("press_release") }.not_to have_enqueued_job(Press::DraftTextJob)

      expect(content.text_entry("press_release")["run_id"]).to eq "run-1"
    end

    it "queues one job for a double click, even when both requests passed the status check" do
      allow_any_instance_of(Press::Content).to receive(:text_status).and_return(nil)

      expect { 2.times { post draft_path("press_release") } }.to have_enqueued_job(Press::DraftTextJob).exactly(:once)

      entry = content.text_entry("press_release")
      expect(entry["status"]).to eq "running"
      expect(Press::DraftTextJob).to have_been_enqueued.with(projekt.id, "press_release", entry["run_id"], admin.id)
      expect(response).to redirect_to(press_adm_projekts_projekt_path(projekt, anchor: "press-texts"))
    end

    it "replaces the stored run when the last one ran too long ago" do
      content.start_text!("press_release", "run-old")

      travel_to((Ai::Settings::JOB_MAX_RUN_TIME + 10.minutes).from_now) do
        expect { post draft_path("press_release") }.to have_enqueued_job(Press::DraftTextJob)
      end
      expect(content.text_entry("press_release")["run_id"]).not_to eq "run-old"
    end

    it "keeps an earlier text while the new draft runs" do
      store("press_release", "Alter Entwurf")

      post draft_path("press_release")

      expect(content.text("press_release")).to eq "Alter Entwurf"
    end

    it "refuses to replace an edited text without confirm=1" do
      store("press_release", "Meine Fassung", edited: true)

      expect { post draft_path("press_release") }.not_to have_enqueued_job(Press::DraftTextJob)

      expect(flash[:alert]).to eq t_de("replace_refused")
      expect(content.text("press_release")).to eq "Meine Fassung"
      expect(content.text_status("press_release")).to eq "done"
    end

    it "replaces an edited text with confirm=1" do
      store("press_release", "Meine Fassung", edited: true)

      expect { post draft_path("press_release", confirm: 1) }.to have_enqueued_job(Press::DraftTextJob)

      expect(content.text_status("press_release")).to eq "running"
    end

    it "needs no confirm over a draft that was not edited" do
      store("press_release", "Erster Entwurf")

      expect { post draft_path("press_release") }.to have_enqueued_job(Press::DraftTextJob)
    end

    it "answers 404 for an unknown kind" do
      post draft_path("flyer")

      expect(response).to have_http_status(:not_found)
      expect(Press::DraftTextJob).not_to have_been_enqueued
    end

    it "ends as failed when queueing the job fails, never a 500" do
      allow(Press::DraftTextJob).to receive(:perform_later).and_raise(StandardError, "queue down")

      post draft_path("press_release")

      expect(response).to redirect_to(press_adm_projekts_projekt_path(projekt, anchor: "press-texts"))
      expect(content.text_status("press_release")).to eq "failed"
    end

    it "does not draft for a project without an evaluable phase" do
      evaluation.projekt_phase_evaluations.destroy_all

      expect { post draft_path("press_release") }.not_to have_enqueued_job(Press::DraftTextJob)

      expect(response).to redirect_to(%r{/press\z|/press#})
      expect(flash[:alert]).to eq I18n.t("adm.projekts.projekts.press.no_evaluation", locale: :de)
    end

    it "is refused for a user who may read the project but not change it" do
      allow_any_instance_of(Adm::Projekts::ProjektPolicy).to receive(:update?).and_return(false)

      expect { post draft_path("press_release") }.not_to have_enqueued_job(Press::DraftTextJob)

      expect(response).to redirect_to(root_path)
      expect(content.text_status("press_release")).to be_nil
    end
  end

  describe "the status" do
    it "is pending without a run" do
      get status_path("press_release")

      expect(response).to have_http_status(:ok)
      expect(response.parsed_body).to eq("status" => "pending", "generated_at" => nil)
    end

    it "follows the kind: running, completed (as the polling button expects it) and failed" do
      content.start_text!("press_release", "run-1")
      get status_path("press_release")
      expect(response.parsed_body["status"]).to eq "running"

      content.finish_text!("press_release", "run-1", "text" => "T", "generated_at" => "2026-11-30T10:00:00+01:00")
      get status_path("press_release")
      expect(response.parsed_body).to eq("status" => "completed", "generated_at" => "2026-11-30T10:00:00+01:00")

      content.start_text!("press_release", "run-2")
      content.fail_text!("press_release", "run-2")
      get status_path("press_release")
      expect(response.parsed_body["status"]).to eq "failed"
    end

    it "reports a run that has run longer than a job may as failed" do
      content.start_text!("press_release", "run-old")

      travel_to((Ai::Settings::JOB_MAX_RUN_TIME + 10.minutes).from_now) do
        get status_path("press_release")
      end

      expect(response.parsed_body["status"]).to eq "failed"
    end

    it "is readable by a user who may read the project but not change it" do
      allow_any_instance_of(Adm::Projekts::ProjektPolicy).to receive(:update?).and_return(false)

      get status_path("press_release")

      expect(response).to have_http_status(:ok)
    end

    it "is refused for a user who may not read the project" do
      content.start_text!("press_release", "run-1")
      allow_any_instance_of(Adm::Projekts::ProjektPolicy).to receive(:show?).and_return(false)

      get status_path("press_release")

      expect(response).to redirect_to(root_path)
      expect(response.body).not_to include("running")
    end
  end

  describe "editing" do
    it "saves the text with edited_at and checks the numbers and the length again" do
      store("press_release", "Alt")

      travel_to Time.zone.local(2026, 11, 30, 10) do
        patch edit_path("press_release"), params: { text: "Mit 73 % Zustimmung" }
      end

      entry = content.text_entry("press_release")
      expect(entry).to include("status" => "done", "text" => "Mit 73 % Zustimmung",
                               "edited_at" => Time.zone.local(2026, 11, 30, 10).iso8601)
      expect(entry["unverified"]).to eq %w[text length]
      expect(response).to redirect_to(press_adm_projekts_projekt_path(projekt, anchor: "press-texts"))
      expect(flash[:notice]).to eq "Gespeichert."
    end

    it "clears the flags for a text that passes" do
      store("amtsblatt", "Alt", unverified: ["text"])

      patch edit_path("amtsblatt"), params: { text: "#{'a' * 900} 57 Vorschläge" }

      expect(content.text_entry("amtsblatt")["unverified"]).to eq []
    end

    it "strips a NUL byte (jsonb rejects it) and stores the rest, never a 500" do
      patch edit_path("press_release"), params: { text: "a#{0.chr}b" }

      expect(response).to redirect_to(press_adm_projekts_projekt_path(projekt, anchor: "press-texts"))
      expect(content.text("press_release")).to eq "ab"
      expect(flash[:notice]).to eq "Gespeichert."
    end

    it "strips a NUL byte sent URL-encoded as %00" do
      patch edit_path("amtsblatt"), params: "text=Zeile%001%0D%0AZeile%002"

      expect(response).to redirect_to(press_adm_projekts_projekt_path(projekt, anchor: "press-texts"))
      expect(content.text("amtsblatt")).to eq "Zeile1\nZeile2"
    end

    it "cuts a very long text to the limit" do
      patch edit_path("social_post"), params: { text: "x" * 12_000 }

      expect(content.text("social_post").length).to eq Adm::Projekts::PressActions::PRESS_TEXT_MAX
    end

    # M4: with or without the draft's facts, an edit never reads the platform
    context "with a Mitmachbox phase" do
      before do
        allow(Mitmachbox).to receive(:configured?).and_return(true)
        allow(Mitmachbox::Client).to receive(:new)
        box = create(:mitmachbox_phase, projekt: projekt, active: true, given_order: 2, mitmachbox_survey_id: "7")
        evaluation.projekt_phase_evaluations.create!(
          projekt_phase: box, status: :completed,
          data: { "phase_id" => box.id, "phase_type" => box.type, "stats" => { "responses_total" => 40 } }
        )
      end

      it "rechecks an edit against the facts of the draft and Consul's figures, never the platform" do
        store("press_release", "Entwurf", facts: { "teilnehmende_gesamt" => 999 })

        patch edit_path("press_release"), params: { text: "#{'a' * 1900} 999 Teilnehmende, 40 Antworten" }

        expect(content.text_entry("press_release")["unverified"]).to eq []
        expect(Mitmachbox::Client).not_to have_received(:new)
      end

      it "rechecks an edit without the draft's facts, never the platform" do
        store("press_release", "Entwurf")

        patch edit_path("press_release"), params: { text: "#{'a' * 1900} 40 Antworten" }

        expect(content.text_entry("press_release")["unverified"]).to eq []
        expect(Mitmachbox::Client).not_to have_received(:new)
      end
    end

    it "flags a number neither the draft's facts nor the current ones back" do
      store("press_release", "Entwurf", facts: { "teilnehmende_gesamt" => 999 })

      patch edit_path("press_release"), params: { text: "#{'a' * 1900} 998 Teilnehmende" }

      expect(content.text_entry("press_release")["unverified"]).to eq ["text"]
    end

    it "keeps the facts of the draft when the text is edited" do
      store("press_release", "Entwurf", facts: { "teilnehmende_gesamt" => 999 })

      patch edit_path("press_release"), params: { text: "Neu" }

      expect(content.text_entry("press_release")["facts"]).to eq("teilnehmende_gesamt" => 999)
    end

    it "normalises line breaks" do
      patch edit_path("social_post"), params: { text: "Zeile 1\r\nZeile 2" }

      expect(content.text("social_post")).to eq "Zeile 1\nZeile 2"
    end

    it "ends a run that is going: its result is no longer written" do
      content.start_text!("press_release", "run-1")

      patch edit_path("press_release"), params: { text: "Eigener Text" }

      expect(content.finish_text!("press_release", "run-1", "text" => "KI")).to be(false)
      expect(content.text("press_release")).to eq "Eigener Text"
    end

    it "refuses a text that is not a string, never a 500" do
      patch edit_path("press_release"), params: { text: { a: "b" } }

      expect(response).to redirect_to(press_adm_projekts_projekt_path(projekt, anchor: "press-texts"))
      expect(flash[:alert]).to eq I18n.t("adm.projekts.projekts.press.content.invalid", locale: :de)
    end

    it "keeps the other kinds and the saved press content" do
      Press::Content.new(projekt).save!("headline" => "Titel")
      store("press_release", "Erster")

      patch edit_path("amtsblatt"), params: { text: "Zweiter" }

      expect(content.text("press_release")).to eq "Erster"
      expect(content.values["headline"]).to eq "Titel"
    end

    it "is refused for a user who may read the project but not change it" do
      allow_any_instance_of(Adm::Projekts::ProjektPolicy).to receive(:update?).and_return(false)

      patch edit_path("press_release"), params: { text: "x" }

      expect(response).to redirect_to(root_path)
      expect(content.text("press_release")).to be_nil
    end
  end

  describe "the DOCX download" do
    def docx_entries(body)
      entries = {}
      Zip::InputStream.open(StringIO.new(body)) do |zip|
        while (entry = zip.get_next_entry)
          entries[entry.name] = zip.read
        end
      end
      entries
    end

    # M13: dated like the PNG and ZIP files
    {
      "press_release" => "pressemitteilung-neue-bibliothek-%s.docx",
      "amtsblatt" => "amtsblatt-neue-bibliothek-%s.docx",
      "social_post" => "social-media-post-neue-bibliothek-%s.docx"
    }.transform_values { |name| format(name, Date.current.iso8601) }.each do |kind, filename|
      it "sends #{kind} as #{filename}" do
        store(kind, "Der Text & mehr")

        get docx_path(kind)

        expect(response).to have_http_status(:ok)
        expect(response.media_type).to eq Press::Docx::CONTENT_TYPE
        expect(response.headers["Content-Disposition"]).to include("attachment").and include(filename)
        expect(docx_entries(response.body)["word/document.xml"]).to include("Der Text &amp; mehr")
      end
    end

    it "answers 404 without a text" do
      get docx_path("press_release")

      expect(response).to have_http_status(:not_found)
    end

    it "answers 404 for an unknown kind" do
      get docx_path("flyer")

      expect(response).to have_http_status(:not_found)
    end

    it "sends the edited text" do
      store("press_release", "Entwurf")
      content.save_text!("press_release", "Meine Fassung", unverified: [])

      get docx_path("press_release")

      expect(docx_entries(response.body)["word/document.xml"]).to include("Meine Fassung")
    end

    it "redirects with texts.failed when the document cannot be built, never a 500" do
      store("press_release", "Text")
      allow(Press::Docx).to receive(:call).and_raise(StandardError, "zip broke")

      get docx_path("press_release")

      expect(response).to redirect_to(press_adm_projekts_projekt_path(projekt, anchor: "press-texts"))
      expect(flash[:alert]).to eq t_de("failed")
    end

    it "is readable by a user who may read the project but not change it" do
      store("press_release", "Text")
      allow_any_instance_of(Adm::Projekts::ProjektPolicy).to receive(:update?).and_return(false)

      get docx_path("press_release")

      expect(response).to have_http_status(:ok)
    end

    it "is refused for a user who may not read the project" do
      store("press_release", "Text")
      allow_any_instance_of(Adm::Projekts::ProjektPolicy).to receive(:show?).and_return(false)

      get docx_path("press_release")

      expect(response).to redirect_to(root_path)
      expect(response.media_type).not_to eq Press::Docx::CONTENT_TYPE
    end
  end

  describe "the press package" do
    it "still contains the drafted press release and Amtsblatt as DOCX" do
      store("press_release", "Pressetext")
      store("amtsblatt", "Amtsblatttext")
      store("social_post", "Social")
      allow(Grover).to receive(:new).and_return(instance_double(Grover, to_png: "\x89PNG\r\n\x1A\nfake".b))

      get press_package_adm_projekts_projekt_path(projekt)

      names = []
      Zip::InputStream.open(StringIO.new(response.body)) do |zip|
        while (entry = zip.get_next_entry)
          names << entry.name
        end
      end
      expect(names).to include("pressemitteilung.docx", "amtsblatt.docx")
      expect(names).not_to include("social-media-post.docx")
    end
  end
end
