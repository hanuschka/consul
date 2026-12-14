require "rails_helper"

describe Press::TextDraft do
  let(:projekt) { create(:projekt) }
  let!(:evaluation) do
    projekt.create_projekt_evaluation!(
      status: :completed, generated_at: Time.current,
      data: {
        "totals" => { "total_participants" => 12 },
        "short_summary" => "GEHEIME ZUSAMMENFASSUNG",
        "key_findings" => [{ "title" => "GEHEIMER BEFUND" }],
        "open_texts" => ["GEHEIMER FREITEXT"]
      }
    )
  end
  let!(:phase) do
    phase = create(:proposal_phase, projekt: projekt, active: true, given_order: 1, phase_tab_name: "Ideensammlung",
                                    start_date: Date.new(2026, 10, 12), end_date: Date.new(2026, 11, 2))
    evaluation.projekt_phase_evaluations.create!(
      projekt_phase: phase, status: :completed,
      data: {
        "phase_id" => phase.id, "phase_type" => phase.type, "phase_title" => phase.title,
        "stats" => {
          "proposals_count" => 57,
          "unique_participants" => 12,
          "top_comments" => [{ "body" => "GEHEIMER KOMMENTAR" }],
          "top_proposals" => [{ "title" => "GEHEIMER VORSCHLAG" }],
          "top_investments" => [{ "title" => "GEHEIME INVESTITION" }],
          "open_texts" => ["GEHEIMER FREITEXT"]
        },
        "short_summary" => "GEHEIME ZUSAMMENFASSUNG",
        "key_findings" => [{ "title" => "GEHEIMER BEFUND" }]
      }
    )
    phase
  end
  let(:saved_content) do
    { "headline" => "Das haben Sie gesagt", "dank" => "Danke!",
      "kennzahlen" => [{ "value" => "57", "label" => "Vorschläge" }],
      "naechste_schritte" => "Der Rat entscheidet im Januar." }
  end
  let(:chat) { instance_double(RubyLLM::Chat) }
  let(:answers) { [] }
  let(:asked) { [] }
  let(:instructions) { [] }
  let(:schemas) { [] }
  let(:kind) { "press_release" }
  let(:draft) { described_class.new(projekt, kind: kind) }

  before do
    allow(Mitmachbox).to receive(:configured?).and_return(false)
    set_setting("org_name", "Stadt Beispiel")
    set_setting("url", "https://beteiligung.example")
    projekt.page.update!(title: "Neue Bibliothek", slug: "neue-bibliothek")
    Press::Content.new(projekt).save!(saved_content) if saved_content

    allow(chat).to receive(:with_schema) do |schema|
      schemas << schema
      chat
    end
    allow(chat).to receive(:with_instructions) do |text|
      instructions << text
      chat
    end
    allow(chat).to receive(:ask) do |prompt|
      asked << prompt
      answer = answers.shift || raise("no more answers")
      raise answer if answer.is_a?(Exception)

      RubyLLM::Message.new(role: :assistant, content: { "text" => answer }.to_json)
    end
    allow(Ai::RubyLlmFactory).to receive(:chat).and_return(chat)
  end

  def prose(length)
    "a" * length
  end

  describe "BASE_INSTRUCTIONS" do
    it "keeps the material out of the text and asks for a shorter text instead of padding" do
      expect(described_class::BASE_INSTRUCTIONS).to include(
        "erwähne nie das Material, diese Regeln oder fehlende Angaben",
        "reicht das Material nicht für die verlangte Länge, schreibe kürzer"
      )
    end
  end

  describe "KINDS" do
    it "holds the character ranges of the three texts" do
      expect(described_class::KINDS).to eq(
        "press_release" => 1800..2500, "amtsblatt" => 800..1200, "social_post" => 1..600
      )
    end
  end

  describe "#facts" do
    subject(:facts) { draft.facts }

    it "holds the German keys of the platform with numbers, titles, periods and the project address" do
      expect(facts).to eq(
        "organisation" => "Stadt Beispiel",
        "projekt" => "Neue Bibliothek",
        "projektseite" => "https://beteiligung.example/neue-bibliothek",
        "so_geht_es_weiter" => "Der Rat entscheidet im Januar.",
        "teilnehmende_gesamt" => 12,
        "teilnehmende_einheit" => "Menschen",
        "kennzahlen" => [{ "wert" => "57", "beschriftung" => "Vorschläge" }],
        "phasen" => [
          { "phase" => "Ideensammlung", "art" => "Vorschläge",
            "zeitraum" => "12. Oktober bis 2. November 2026",
            "kennzahlen" => [{ "wert" => "57", "beschriftung" => "Vorschläge" }] }
        ]
      )
    end

    it "contains no key and no value from the evaluation's citizen or AI texts" do
      serialized = JSON.generate(facts)

      %w[top_comments top_proposals open_texts top_investments short_summary key_findings].each do |key|
        expect(serialized).not_to include(key)
      end
      expect(serialized).not_to include("GEHEIM")
    end

    # The period as the graphics write it, so the text can quote it as is.
    it "writes a one-day period as one date and leaves a phase without dates without one" do
      period = -> { described_class.new(projekt, kind: kind).facts["phasen"].first["zeitraum"] }

      phase.update!(start_date: Date.new(2026, 11, 2), end_date: Date.new(2026, 11, 2))
      expect(period.call).to eq "2. November 2026"

      phase.update_columns(start_date: nil, end_date: nil)
      expect(period.call).to be_nil
    end

    context "with a Mitmachbox phase" do
      before do
        box = create(:mitmachbox_phase, projekt: projekt, active: true, given_order: 2,
                                        phase_tab_name: "Vor Ort",
                                        start_date: Date.new(2026, 11, 1), end_date: Date.new(2026, 12, 31))
        evaluation.projekt_phase_evaluations.create!(
          projekt_phase: box, status: :completed,
          data: { "phase_id" => box.id, "phase_type" => box.type, "phase_title" => box.title }
        )
      end

      it "describes its kind of participation instead of repeating the word Mitmachbox" do
        box_facts = facts["phasen"].find { |entry| entry["phase"] == "Vor Ort" }

        expect(box_facts).to include("art" => "Umfrage mit der Mitmachbox vor Ort",
                                     "zeitraum" => "1. November bis 31. Dezember 2026")
      end
    end

    context "without saved content" do
      let(:saved_content) { nil }

      # M1: saved figures only, as for the graphics; the phase's own figure stays
      it "has no next steps and no press figures, never the evaluation's unsaved suggestion" do
        expect(facts["so_geht_es_weiter"]).to be_nil
        expect(facts["kennzahlen"]).to eq([])
        expect(facts["phasen"].first["kennzahlen"]).to eq([{ "wert" => "57", "beschriftung" => "Vorschläge" }])
      end
    end

    # I1: several counting phases sum up participations, not people
    context "with two phases that count participants" do
      before do
        other = create(:projekt_phase, :voting_phase, projekt: projekt, active: true, given_order: 2,
                                                      phase_tab_name: "Abstimmung")
        evaluation.projekt_phase_evaluations.create!(
          projekt_phase: other, status: :completed,
          data: { "phase_id" => other.id, "phase_type" => other.type, "phase_title" => other.title,
                  "stats" => { "participants_count" => 30 } }
        )
      end

      it "gives the sum with the unit Teilnahmen" do
        expect(facts).to include("teilnehmende_gesamt" => 42, "teilnehmende_einheit" => "Teilnahmen")
      end

      it "tells the model to write Teilnahmen, not people" do
        expect(described_class::BASE_INSTRUCTIONS).to include("teilnehmende_einheit", "schreibe dann „Teilnahmen“ und nie")
      end
    end

    context "without an instance url" do
      before { set_setting("url", "") }

      it "has no project page address" do
        expect(facts["projektseite"]).to be_nil
      end

      # M2: no instruction to name a link that does not exist
      it "asks for no link in any kind's instructions" do
        described_class::KINDS.each_key do |each_kind|
          text = described_class.new(projekt, kind: each_kind).instructions

          expect(text).not_to include("Mehr Informationen unter", "Weitere Informationen finden Sie unter",
                                      "Adresse aus projektseite")
          expect(text).to include(described_class::NO_LINK_INSTRUCTION)
        end
      end
    end

    it "asks for the link to the project page when there is an address" do
      {
        "press_release" => "Mehr Informationen unter", "amtsblatt" => "Weitere Informationen finden Sie unter",
        "social_post" => "Die letzte Zeile ist die Adresse aus projektseite"
      }.each do |each_kind, phrase|
        text = described_class.new(projekt, kind: each_kind).instructions

        expect(text).to include(phrase)
        expect(text).not_to include(described_class::NO_LINK_INSTRUCTION)
      end
    end

    it "leaves out a phase that is not selected" do
      Press::Content.new(projekt).tap do |content|
        other = create(:budget_phase, projekt: projekt, active: true, given_order: 2, phase_tab_name: "Bürgerbudget")
        evaluation.projekt_phase_evaluations.create!(
          projekt_phase: other, status: :completed,
          data: { "phase_id" => other.id, "phase_type" => other.type, "phase_title" => other.title,
                  "stats" => { "investments_count" => 9 } }
        )
        content.select_phases!([phase.id])
      end

      expect(described_class.new(projekt, kind: kind).facts["phasen"].map { |entry| entry["phase"] }).to eq ["Ideensammlung"]
    end
  end

  describe "#call" do
    let(:good) { prose(2000) }

    before { answers << good }

    it "asks the chat once with the feature label, the schema and the platform's instructions" do
      result = draft.call

      expect(Ai::RubyLlmFactory).to have_received(:chat).with(feature: "press.press_release")
      expect(schemas.first).to eq(
        type: "object", additionalProperties: false, required: %w[text],
        properties: { text: { type: "string", description: "Der fertige Text, genau so, wie er veröffentlicht würde." } }
      )
      expect(instructions.first).to include(described_class::BASE_INSTRUCTIONS, described_class::KIND_INSTRUCTIONS["press_release"])
      expect(instructions.first).to include("[Zitat Bürgermeister/in]", "Phase")
      expect(instructions.first).not_to match(/Umfrage|Mitmachbox|Kernaussagen/)
      expect(asked.size).to eq 1
      expect(result).to include("text" => good, "unverified" => [])
      expect(result["generated_at"]).to be_present
      expect(Time.iso8601(result["generated_at"])).to be_within(1.minute).of(Time.current)
    end

    it "uses its own feature label per kind and is known to the usage records" do
      expect(AiUsageRecord::FEATURES).to include("press.press_release", "press.amtsblatt", "press.social_post")

      described_class::KINDS.each_key do |each_kind|
        expect(described_class::FEATURES.fetch(each_kind)).to eq "press.#{each_kind}"
        expect(described_class::KIND_INSTRUCTIONS).to have_key(each_kind)
      end
    end

    it "keeps the placeholder for the mayor's quote only in the press release instructions" do
      expect(described_class::KIND_INSTRUCTIONS["press_release"]).to include("[Zitat Bürgermeister/in]")
      expect(described_class::KIND_INSTRUCTIONS["amtsblatt"]).not_to include("[Zitat Bürgermeister/in]")
    end

    it "prepends the evaluation context of the instance" do
      set_setting("ai.evaluation_context", "Stadt Beispiel hat 20.000 Einwohner.")

      draft.call

      expect(instructions.first).to start_with(Ai::EvaluationContext::LABEL)
      expect(instructions.first).to include("Stadt Beispiel hat 20.000 Einwohner.", described_class::BASE_INSTRUCTIONS)
    end

    it "sends the facts as the material and nothing from the evaluation texts" do
      draft.call

      expect(asked.first).to start_with("Material (JSON):\n")
      expect(JSON.parse(asked.first.delete_prefix("Material (JSON):\n"))).to eq draft.facts
      expect(asked.first + instructions.first).not_to include("GEHEIM")
      %w[top_comments top_proposals open_texts top_investments short_summary key_findings].each do |key|
        expect(asked.first).not_to include(key)
      end
    end

    it "normalises CRLF and collapses three or more line breaks" do
      answers.replace(["Titel\r\n\r\n\r\n\r\nText\rEnde\n\n\n\n#{prose(1900)}\n"])

      text = draft.call["text"]

      expect(text).not_to include("\r")
      expect(text).not_to match(/\n{3,}/)
      expect(text).to start_with("Titel\n\nText\nEnde\n\n")
      expect(text).to eq text.strip
    end

    it "records the configured model when the answer names none" do
      allow(Ai::Settings).to receive(:current_llm_model).and_return("gpt-test")

      expect(draft.call["model"]).to eq "gpt-test"
    end

    it "records the model the answer names" do
      allow(chat).to receive(:ask).and_return(
        RubyLLM::Message.new(role: :assistant, content: { "text" => good }.to_json, model: "gpt-answer")
      )

      expect(draft.call["model"]).to eq "gpt-answer"
    end

    context "with a number the facts do not back" do
      let(:bad) { "Es machten 73 % mit. #{prose(2000)}" }
      let(:good) { prose(2000) }

      before { answers.replace([bad, good]) }

      it "asks once more in the same chat naming the number, and takes the repaired text" do
        result = draft.call

        expect(asked.size).to eq 2
        expect(asked.last).to eq "Diese Zahlen stehen nicht im Material: 73 %. Ersetze sie durch Zahlen aus dem Material oder lass sie weg."
        expect(result).to include("text" => good, "unverified" => [])
      end

      it "lists text in unverified when the repaired text still has an unbacked number" do
        answers.replace([bad, "Immer noch 73 %. #{prose(2000)}"])

        result = draft.call

        expect(asked.size).to eq 2
        expect(result["unverified"]).to eq ["text"]
        expect(result["text"]).to start_with("Immer noch")
      end

      it "never asks a third time" do
        answers.replace([bad, bad, good])

        draft.call

        expect(asked.size).to eq 2
      end
    end

    context "with a text of the wrong length" do
      it "names the range in one repair request for a too short text" do
        answers.replace([prose(100), good])

        result = draft.call

        expect(asked.last).to eq(
          "Der Text hat 100 Zeichen. Er soll zwischen 1.800 und 2.500 Zeichen lang sein " \
          "(Leerzeichen zählen mit). Schreibe ihn länger, wenn das Material es hergibt, " \
          "aber fülle nicht mit Wiederholungen oder Erklärungen auf."
        )
        expect(result["unverified"]).to eq []
      end

      it "names the maximum for a too long text" do
        answers.replace([prose(2600), good])

        draft.call

        expect(asked.last).to eq "Der Text hat 2.600 Zeichen. Er darf höchstens 2.500 Zeichen lang sein " \
                                 "(Leerzeichen zählen mit). Kürze ihn."
      end

      it "puts both problems into one request" do
        answers.replace(["73 % #{prose(10)}", good])

        draft.call

        expect(asked.size).to eq 2
        expect(asked.last).to include("73 %", "Der Text hat")
      end

      it "lists length in unverified when the repair does not fix it" do
        answers.replace([prose(100), prose(120)])

        expect(draft.call["unverified"]).to eq ["length"]
      end

      it "lists text and length when both stay wrong" do
        answers.replace(["81 % #{prose(100)}", "73 % #{prose(100)}"])

        expect(draft.call["unverified"]).to eq %w[text length]
      end

      it "keeps the first draft when the repair is worse (fewer problems win)" do
        first = "81 % #{prose(2000)}"
        answers.replace([first, "73 % #{prose(100)}"])

        result = draft.call

        expect(result["text"]).to eq first
        expect(result["unverified"]).to eq ["text"]
      end

      it "takes the repair when it has fewer problems" do
        repaired = prose(2000)
        answers.replace(["81 % #{prose(100)}", repaired])

        result = draft.call

        expect(result["text"]).to eq repaired
        expect(result["unverified"]).to eq []
      end

      it "takes the repair on a tie, even if it is the longer way off" do
        repaired = prose(50)
        answers.replace([prose(1000), repaired])

        result = draft.call

        expect(result["text"]).to eq repaired
        expect(result["unverified"]).to eq ["length"]
      end

      it "records the model of the answer that was kept" do
        first = "81 % #{prose(2000)}"
        answers.replace([first, "73 % #{prose(100)}"])
        allow(chat).to receive(:ask) do |prompt|
          asked << prompt
          model = asked.size == 1 ? "first-model" : "repair-model"
          RubyLLM::Message.new(role: :assistant, content: { "text" => answers.shift }.to_json, model: model)
        end

        expect(draft.call["model"]).to eq "first-model"
      end
    end

    context "when the repair round fails" do
      it "keeps the first draft with its flags" do
        answers.replace(["73 % #{prose(2000)}", RuntimeError.new("provider down")])

        result = draft.call

        expect(result["text"]).to start_with("73 %")
        expect(result["unverified"]).to eq ["text"]
      end

      it "keeps the first draft when the repair answer is empty" do
        answers.replace([prose(100), "  "])

        result = draft.call

        expect(result["text"]).to eq prose(100)
        expect(result["unverified"]).to eq ["length"]
      end
    end

    context "when the AI gives no usable text" do
      it "raises Failed for an empty text" do
        answers.replace(["   "])

        expect { draft.call }.to raise_error(described_class::Failed)
      end

      it "raises Failed when the answer is not a JSON object" do
        allow(chat).to receive(:ask).and_return(RubyLLM::Message.new(role: :assistant, content: "no json at all"))

        expect { draft.call }.to raise_error(described_class::Failed)
      end

      it "lets an error of the provider pass" do
        answers.replace([RuntimeError.new("provider down")])

        expect { draft.call }.to raise_error(RuntimeError, "provider down")
      end
    end

    context "for the Amtsblatt" do
      let(:kind) { "amtsblatt" }

      it "uses its own label, instructions and range" do
        answers.replace([prose(1000)])

        result = draft.call

        expect(Ai::RubyLlmFactory).to have_received(:chat).with(feature: "press.amtsblatt")
        expect(instructions.first).to include(described_class::KIND_INSTRUCTIONS["amtsblatt"])
        expect(result["unverified"]).to eq []
      end

      it "flags a text outside 800 to 1200 characters" do
        answers.replace([prose(1300), prose(1300)])

        expect(draft.call["unverified"]).to eq ["length"]
      end
    end

    context "for the social post" do
      let(:kind) { "social_post" }
      let(:link) { "https://beteiligung.example/neue-bibliothek" }

      it "appends the project address on its own line when it is missing" do
        answers.replace(["Danke an alle."])

        result = draft.call

        expect(result["text"]).to eq "Danke an alle.\n#{link}"
        expect(result["unverified"]).to eq []
      end

      it "does not append it twice" do
        answers.replace(["Danke an alle.\n#{link}"])

        expect(draft.call["text"]).to eq "Danke an alle.\n#{link}"
      end

      it "counts the link in the 600 characters and its digits never back a number" do
        answers.replace([prose(590), prose(590)])

        result = draft.call

        expect(result["unverified"]).to eq ["length"]
        expect(asked.last).to include("(Leerzeichen und Link zählen mit)")
      end

      it "adds no address when the instance has no url" do
        set_setting("url", "")
        answers.replace(["Danke an alle."])

        expect(described_class.new(projekt, kind: kind).call["text"]).to eq "Danke an alle."
      end
    end
  end

  describe "#call, what a draft stores for later" do
    it "names the phases and the facts the text was built from" do
      answers.replace([prose(2000)])

      result = draft.call

      expect(result["phase_ids"]).to eq [phase.id]
      expect(result["facts"]).to eq draft.facts
      expect(draft.phase_ids).to eq [phase.id]
    end
  end

  # M4: an edit is rechecked against the draft's facts and what Consul holds,
  # never against the platform.
  describe "#recheck" do
    let(:snapshot) { { "teilnehmende_gesamt" => 999 } }

    it "backs a number by the snapshot" do
      expect(draft.recheck("999 Teilnehmende #{prose(2000)}", snapshot: nil)).to eq ["text"]
      expect(draft.recheck("999 Teilnehmende #{prose(2000)}", snapshot: snapshot)).to eq []
    end

    it "still backs a number Consul holds now, which the snapshot lacks" do
      expect(draft.recheck("57 Vorschläge von 12 #{prose(2000)}", snapshot: snapshot)).to eq []
    end

    it "flags a number neither of them backs, and the length" do
      expect(draft.recheck("998 Teilnehmende #{prose(2000)}", snapshot: snapshot)).to eq ["text"]
      expect(draft.recheck("57 Vorschläge", snapshot: snapshot)).to eq ["length"]
    end

    it "ignores an empty or odd snapshot" do
      expect(draft.recheck("999 #{prose(2000)}", snapshot: {})).to eq ["text"]
      expect(draft.recheck("999 #{prose(2000)}", snapshot: "x")).to eq ["text"]
    end

    context "with a Mitmachbox phase whose figures come from the platform" do
      let(:reports) do
        instance_double(Mitmachbox::Resources::Reports, find: {
                          "insights" => { "status" => "approved",
                                          "content" => { "headline" => [{ "value" => "412", "label" => "Stimmen" }] } }
                        })
      end

      before do
        allow(Mitmachbox).to receive(:configured?).and_return(true)
        allow(Mitmachbox::Client).to receive(:new).and_return(instance_double(Mitmachbox::Client, reports: reports))
        box = create(:mitmachbox_phase, projekt: projekt, active: true, given_order: 2, mitmachbox_survey_id: "7")
        evaluation.projekt_phase_evaluations.create!(
          projekt_phase: box, status: :completed,
          data: { "phase_id" => box.id, "phase_type" => box.type, "stats" => { "responses_total" => 40 } }
        )
      end

      it "never asks the platform, with or without a snapshot" do
        text = "40 Antworten #{prose(2000)}"

        expect(draft.recheck(text, snapshot: nil)).to eq []
        expect(draft.recheck("412 Stimmen #{prose(2000)}", snapshot: { "wert" => "412" })).to eq []
        expect(draft.recheck("412 Stimmen #{prose(2000)}", snapshot: nil)).to eq ["text"]
        expect(Mitmachbox::Client).not_to have_received(:new)
      end
    end
  end

  describe "#unverified_for" do
    it "checks a text on its own, as for an edited text" do
      expect(draft.unverified_for(prose(2000))).to eq []
      expect(draft.unverified_for("73 % #{prose(10)}")).to eq %w[text length]
      expect(draft.unverified_for("#{prose(2000)} 57 Vorschläge vom 12.10.2026")).to eq []
    end
  end

  it "refuses an unknown kind" do
    expect { described_class.new(projekt, kind: "flyer") }.to raise_error(ArgumentError)
  end
end
