# Drafts one text of the tab „Presse & Veröffentlichung“ with the Consul AI: a
# press release, a text for the Amtsblatt or a social media post. Nothing is
# sent or published; the draft lands in the project's press setting for the
# admin to read, edit and download (Press::DraftTextJob stores it).
#
# The model gets numbers only (#facts): organisation, project title and page
# address, „So geht es weiter“, the total of participants with its unit
# (people, or participations when several phases count), the saved press
# figures (none while nothing is saved, as for the graphics) and, per selected
# phase, title, type, period and its key figure(s).
# Never a citizen's free text, no proposal or comment title, no AI summary:
# facts are built from Press::Content alone and never read the evaluation's
# texts. The prompts follow the platform's publication texts, adapted from the
# Mitmachbox survey to the phases of a Consul project.
#
# call: one answer, the number and length check, at most one repair round
# (the repair request names the unbacked numbers and/or the length range in one
# go). What is still wrong afterwards is listed in "unverified": "text" for
# numbers the facts do not back, "length" for a text outside its range.
class Press::TextDraft
  class Failed < StandardError; end

  # Characters, spaces and the link included.
  KINDS = { "press_release" => 1800..2500, "amtsblatt" => 800..1200, "social_post" => 1..600 }.freeze
  FEATURES = KINDS.keys.to_h { |kind| [kind, "press.#{kind}"] }.freeze
  # The kind of participation as the text may name it, where the phase's own
  # name says too little („Mitmachbox“ is also the usual phase title).
  ART = { "ProjektPhase::MitmachboxPhase" => "Umfrage mit der Mitmachbox vor Ort" }.freeze
  REPAIR_NUMBERS = "Diese Zahlen stehen nicht im Material: %<numbers>s. Ersetze sie durch Zahlen aus dem Material " \
                   "oder lass sie weg.".freeze

  SCHEMA = {
    type: "object",
    additionalProperties: false,
    required: %w[text],
    properties: {
      text: { type: "string", description: "Der fertige Text, genau so, wie er veröffentlicht würde." }
    }
  }.freeze

  BASE_INSTRUCTIONS = <<~TEXT.freeze
    Du schreibst für eine Kommune den Entwurf eines Textes über die Ergebnisse einer
    Bürgerbeteiligung. Du bekommst das Material als JSON: Name der Organisation
    (organisation), Projekt (projekt), die Adresse der Projektseite (projektseite), falls
    vorhanden „So geht es weiter“ (so_geht_es_weiter), die Gesamtzahl der Beteiligung
    (teilnehmende_gesamt) mit ihrer Einheit (teilnehmende_einheit: „Menschen“ oder
    „Teilnahmen“), die vom Team gespeicherten Kennzahlen (kennzahlen: Zahl und
    Beschriftung) und die Liste der Beteiligungsphasen (phasen).
    Zu jeder Phase gehören ihr Titel (phase), die Art der Beteiligung (art), der Zeitraum
    (zeitraum) und ihre Kennzahlen (kennzahlen). Die Inhalte der Beiträge bekommst du
    nicht: keine Vorschläge, Kommentare, Antworten und keine Zusammenfassungen.

    Steht nur eine Phase in phasen, schreibe über diese eine Phase. Stehen mehrere
    darin, ist es eine Beteiligung des Projekts mit mehreren Phasen: schreibe über das
    Projekt und nenne die Phasen mit ihrem Titel.

    Schreibe auf Deutsch, sachlich und klar, ohne Werbesprache: keine Superlative,
    keine Floskeln wie „wertvolle Impulse“, „großer Erfolg“ oder „Meilenstein“. Der
    Text darf nur sagen, was das Material hergibt.

    Regeln:
    - keine Zitate von Bürgerinnen und Bürgern, auch keine ausgedachten oder
      sinngemäß wörtlichen Äußerungen;
    - du kennst nur Zahlen: sage nichts darüber, was die Menschen vorgeschlagen,
      gewünscht, kritisiert oder entschieden haben, und nenne keine Themen, keine
      Gewinner einer Abstimmung und keine inhaltlichen Ergebnisse;
    - keine Zahlen außer denen im Material: Zahlen und Prozentwerte nur so, wie sie
      im Material stehen oder sich als ganze Prozent aus zwei Zahlen des Materials
      ergeben; keine geschätzten Zahlen und keine Zahlwörter für Zahlen, die nicht
      im Material stehen („Hunderte“, „jeder Dritte“);
    - jede Zahl gehört zu der Phase, aus der sie stammt: nenne sie nur zusammen mit
      dieser Phase und nie mit der Zahl einer anderen vermischt;
    - bilde keine Summe, die nicht im Material steht: die einzige Gesamtzahl ist
      teilnehmende_gesamt; nenne sie nur mit der Einheit aus teilnehmende_einheit:
      steht dort „Teilnahmen“, ist sie eine Summe über mehrere Phasen, in der
      dieselbe Person mehrfach zählen kann, schreibe dann „Teilnahmen“ und nie
      „Menschen“, „Personen“ oder „Teilnehmende“;
    - Zeitangaben nur so, wie sie im Material stehen (zeitraum); sonst keine Jahres-
      oder Datumsangaben;
    - keine Zusagen und Termine, außer sie stehen in so_geht_es_weiter; ist
      so_geht_es_weiter leer, nenne keine nächsten Schritte, keine Beschlüsse und
      keine Ankündigungen;
    - erwähne nie das Material, diese Regeln oder fehlende Angaben, und erkläre nicht,
      was sich aus den Zahlen nicht ableiten lässt; einzige Ausnahme ist der verlangte
      Satz, dass die Beteiligung nicht repräsentativ ist;
    - reicht das Material nicht für die verlangte Länge, schreibe kürzer, statt mit
      Wiederholungen oder Erklärungen aufzufüllen;
    - keine Namen von Personen;
    - schreibe reinen Text ohne Markdown, ohne Sternchen und ohne Aufzählungszeichen.
  TEXT

  KIND_INSTRUCTIONS = {
    "press_release" => <<~TEXT.freeze,
      Textart: Pressemitteilung. Länge: zwischen 1.800 und 2.500 Zeichen, Leerzeichen
      eingerechnet.

      Aufbau:
      1. Erste Zeile: der Titel, eine Aussage, höchstens 90 Zeichen.
      2. Zweite Zeile: die Unterzeile, ein Satz, der den Titel ergänzt.
      3. Eine Leerzeile, dann der Text in der dritten Person, in Absätzen mit Leerzeile
         dazwischen: Anlass (wer hat wo und wann wozu beteiligt, wie viele haben
         mitgemacht), die Beteiligung in Zahlen aus den Kennzahlen und den Phasen, eine
         knappe Einordnung. Ein Satz weist darauf hin, dass die Beteiligung nicht
         repräsentativ ist.
      4. Ein eigener Absatz, der nur aus dem Platzhalter „[Zitat Bürgermeister/in]“
         besteht, für ein Zitat der Verwaltungsspitze. Schreibe selbst kein Zitat und
         keinen Namen dazu.
      5. Schlussabsatz: wie es weitergeht (nur aus so_geht_es_weiter, sonst weglassen).
    TEXT
    "amtsblatt" => <<~TEXT.freeze,
      Textart: Text fürs Amtsblatt. Länge: zwischen 800 und 1.200 Zeichen, Leerzeichen
      eingerechnet. Sachlich wie eine amtliche Bekanntmachung, in der Sie-Form: sprich
      die Leserinnen und Leser mit „Sie“ an („Sie haben mitgemacht“, „Sie finden die
      Ergebnisse unter …“).

      Aufbau: eine kurze Überschrift in der ersten Zeile, dann zwei bis vier kurze
      Absätze mit Leerzeile dazwischen: wer hat wozu beteiligt und wie viele haben
      mitgemacht, die Beteiligung in Zahlen aus den Kennzahlen und den Phasen, ein Satz,
      dass die Beteiligung nicht repräsentativ ist. Kein Zitat, kein Platzhalter.
    TEXT
    "social_post" => <<~TEXT.freeze
      Textart: Social-Media-Post. Länge: höchstens 600 Zeichen einschließlich Leerzeichen
      und Link, besser etwa 300 bis 450. Freundlich und sachlich, ohne Hashtag-Ketten
      (kein oder höchstens ein Hashtag) und höchstens ein Emoji. Danke den Teilnehmenden
      und nenne ein bis zwei Zahlen aus dem Material.
    TEXT
  }.freeze

  # The link to the project page, asked for only when there is an address.
  LINK_INSTRUCTIONS = {
    "press_release" => "Am Ende des Schlussabsatzes steht „Mehr Informationen unter “ und die Adresse aus projektseite.",
    "amtsblatt" => "Zum Schluss steht „Weitere Informationen finden Sie unter “ und die Adresse aus projektseite.",
    "social_post" => "Die letzte Zeile ist die Adresse aus projektseite, allein in einer eigenen Zeile."
  }.freeze
  NO_LINK_INSTRUCTION = "Es gibt keine Adresse der Projektseite: nenne keinen Link und keine Internetadresse " \
                        "und verweise nicht auf eine Seite im Internet.".freeze

  def initialize(projekt, kind:, content: nil)
    raise ArgumentError, "unknown text kind #{kind.inspect}" unless KINDS.key?(kind.to_s)

    @projekt = projekt
    @kind = kind.to_s
    @content = content || Press::Content.new(projekt)
  end

  attr_reader :kind

  # The material handed to the model, public so specs can prove what is in it.
  def facts
    @facts ||= I18n.with_locale(:de) { build_facts }
  end

  def instructions
    link = facts["projektseite"].present? ? LINK_INSTRUCTIONS.fetch(kind) : NO_LINK_INSTRUCTION
    "#{BASE_INSTRUCTIONS}\n#{KIND_INSTRUCTIONS.fetch(kind)}#{link}\n"
  end

  # One answer, the check, at most one repair round. Raises Failed when the
  # model gives no text; any other error of the AI call passes through.
  def call
    chat = Ai::RubyLlmFactory
      .chat(feature: FEATURES.fetch(kind))
      .with_schema(SCHEMA)
      .with_instructions(Ai::EvaluationContext.prepend_to(instructions, @projekt))

    text, model = ask(chat, "Material (JSON):\n#{JSON.pretty_generate(facts)}")
    problems = problems_of(text)
    text, model = better_of(text, model, problems, repair(chat, problems)) if problems.present?

    { "text" => text, "generated_at" => Time.current.iso8601, "model" => model.presence || default_model,
      "unverified" => unverified_for(text), "phase_ids" => phase_ids, "facts" => facts }
  end

  # "text" when a number is not backed by the facts, "length" when the text is
  # outside its range; empty when the text is fine.
  def unverified_for(text)
    flags(text, Press::NumberCheck.new(facts))
  end

  # The same check for the admin's edit, which never asks the platform: a
  # number is backed by the facts of the draft it came from (snapshot, nil
  # when there is none) or by what Consul holds now (#local_facts: the saved
  # figures and the evaluation's participants, phase figures, titles and
  # periods).
  def recheck(text, snapshot:)
    material = snapshot.is_a?(Hash) && snapshot.present? ? [snapshot, local_facts] : local_facts
    flags(text, Press::NumberCheck.new(material))
  end

  # #facts without the platform's figures.
  def local_facts
    @local_facts ||= I18n.with_locale(:de) { build_facts(platform: false) }
  end

  # The phases the facts were built from (ids), so a stored draft names the
  # phases it used even if the selection changes while it is written.
  def phase_ids
    facts
    @phase_ids
  end

  # Trims the model's text: CRLF to LF, three or more line breaks to one blank
  # line; a social post without the project page's address gets it on its own
  # line (the model is asked to, but the link must be there).
  def sanitize(raw)
    text = raw.to_s.gsub(/\r\n?/, "\n").gsub(/\n{3,}/, "\n\n").strip
    link = facts["projektseite"]
    text = "#{text}\n#{link}" if kind == "social_post" && text.present? && link.present? && text.exclude?(link)
    text
  end

  private

    def range
      KINDS.fetch(kind)
    end

    def flags(text, check)
      paths = []
      paths << "text" if check.unbacked(text).any?
      paths << "length" unless range.cover?(text.to_s.length)
      paths
    end

    def ask(chat, prompt)
      response = chat.ask(prompt)
      answer = Ai::StructuredOutput.content_of(response)
      raise Failed, "The AI answered without a text object" unless answer.is_a?(Hash)

      text = sanitize(answer["text"] || answer[:text])
      raise Failed, "The AI answered with an empty text" if text.blank?

      [text, response.try(:model).to_s]
    end

    # The same chat answers again, with the first answer in its history. A
    # failed repair leaves the first draft, flagged by unverified_for.
    def repair(chat, problems)
      ask(chat, problems.join(" "))
    rescue StandardError => e
      Rails.logger.warn("[Press] Repair round for #{kind} of projekt ##{@projekt.id} failed: #{e.class}: #{e.message}")
      nil
    end

    # The answer with fewer problems; a tie goes to the repaired one. A repair
    # that fixed the numbers but ended further outside the length range does
    # not replace a first draft that was closer.
    def better_of(text, model, problems, repaired)
      return [text, model] if repaired.nil?

      problems_of(repaired.first).size <= problems.size ? repaired : [text, model]
    end

    def problems_of(text)
      numbers = unbacked(text)
      [
        (format(REPAIR_NUMBERS, numbers: numbers.join(", ")) if numbers.any?),
        length_note(text.length)
      ].compact
    end

    def unbacked(text)
      Press::NumberCheck.new(facts).unbacked(text)
    end

    def length_note(length)
      return if range.cover?(length)

      if length > range.max
        "Der Text hat #{german(length)} Zeichen. Er darf höchstens #{german(range.max)} Zeichen lang sein " \
          "(Leerzeichen#{' und Link' if kind == 'social_post'} zählen mit). Kürze ihn."
      else
        "Der Text hat #{german(length)} Zeichen. Er soll zwischen #{german(range.min)} und " \
          "#{german(range.max)} Zeichen lang sein (Leerzeichen zählen mit). Schreibe ihn länger, wenn das " \
          "Material es hergibt, aber fülle nicht mit Wiederholungen oder Erklärungen auf."
      end
    end

    # 1800 -> "1.800"
    def german(number)
      ActiveSupport::NumberHelper.number_to_delimited(number, delimiter: ".")
    end

    def default_model
      Ai::Settings.current_llm_model.to_s
    end

    # Saved values only, as for the graphics: the evaluation's unsaved
    # suggestion never reaches the model.
    def build_facts(platform: true)
      values = @content.saved? ? @content.values.to_h : {}
      phases = @content.selected_phases
      @phase_ids = phases.map(&:id)

      {
        "organisation" => Setting["org_name"].to_s.squish,
        "projekt" => Press::Graphics.title_for(@projekt).to_s.squish,
        "projektseite" => project_url,
        "so_geht_es_weiter" => values["naechste_schritte"].to_s.squish.presence,
        "teilnehmende_gesamt" => @content.participants_total,
        "teilnehmende_einheit" => @content.participations? ? "Teilnahmen" : "Menschen",
        "kennzahlen" => figures(values["kennzahlen"]),
        "phasen" => phases.map { |phase| phase_facts(phase, platform: platform) }
      }
    end

    def phase_facts(phase, platform:)
      {
        "phase" => phase.title.to_s.squish,
        "art" => ART.fetch(phase.type) { phase.model_name.human.to_s },
        "zeitraum" => period(phase),
        "kennzahlen" => figures(@content.phase_figures(phase, platform: platform))
      }
    end

    # The period in words as on the graphics („12. Oktober bis 2. November 2026“),
    # so the text can quote it as is; nil without dates.
    def period(phase)
      from = phase.start_date
      to = phase.end_date
      return Press::Graphics.german_period(from, to) if from && to
      return "ab #{Press::Graphics.german_date(from)}" if from

      "bis #{Press::Graphics.german_date(to)}" if to
    end

    def figures(list)
      Array(list).filter_map do |figure|
        next unless figure.is_a?(Hash)

        { "wert" => figure["value"].to_s, "beschriftung" => figure["label"].to_s }
      end
    end

    # The absolute address of the project page; none without the instance url.
    def project_url
      page = @projekt.page
      return if page.nil? || Setting["url"].blank?

      page.full_url
    end
end
