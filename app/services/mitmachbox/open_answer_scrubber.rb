# Removes personal data from a citizen's free text before the text is counted,
# quoted or sent to the AI (CON-3434): mail addresses (also written out as
# "name (at) web punkt de"), URLs, social handles, phone numbers, street +
# house number, IBANs and names. Every hit becomes PLACEHOLDER.
#
#   Mitmachbox::OpenAnswerScrubber.scrub("Ruf mich an: 0821 123456").text
#   # => "Ruf mich an: [entfernt]"
#
# The scrubber is deliberately greedy: a missed match leaks personal data, a
# false match only costs a word. Rules run in a fixed order (IBAN, mail, URL,
# handle, phone, street, salutation, introduction, first name, sign-off) so
# the digits of an IBAN are never read as a phone number and the domain of a
# mail address never as a URL.
#
# Names are recognised by form, not understood:
#   - a salutation (Herr, Frau, Familie, Dr., Prof. ...) plus the capitalised
#     word(s) after it,
#   - a first name from config/mitmachbox/vornamen.txt plus a capitalised
#     word (case-sensitive, so "max. 3 Stunden" stays),
#   - "ich heiße ...", "Name: ..." and a first name or last word after a
#     closing greeting ("Viele Grüße Anna").
# A first name alone ("Anna hat gesagt") or a surname alone is not found.
#
# Ruby's \w and \s are ASCII only, so every class below spells out \p{L},
# \p{N} and [[:space:]] (no-break spaces appear in pasted text).
class Mitmachbox::OpenAnswerScrubber
  PLACEHOLDER = "[entfernt]".freeze
  NAMES_FILE = Rails.root.join("config/mitmachbox/vornamen.txt")

  # `text` is the scrubbed text; `changed?` tells whether anything was removed.
  Result = Data.define(:text, :changed) do
    def changed? = changed
  end

  # Invisible characters people (or pastes) put into words: zero-width
  # space/joiners, word joiner, soft hyphen, byte order mark. They are dropped
  # first so "ma<ZWSP>x@web.de" cannot slip through.
  INVISIBLE = /[\u200B-\u200D\u2060\u00AD\uFEFF]/

  SPACE = "[[:space:]]".freeze
  # Horizontal space only: names do not run across line breaks.
  HSPACE = "[ \\t\\u00a0\\u202f]".freeze
  NAME_WORD = "\\p{Lu}[\\p{L}'’-]+".freeze

  # ---- IBAN -------------------------------------------------------------
  IBAN = /(?<![\p{L}\p{N}])[A-Z]{2}\d{2}(?:#{SPACE}?[A-Z0-9]{4}){3,7}(?:#{SPACE}?[A-Z0-9]{1,3})?(?![\p{L}\p{N}])/i

  # ---- mail -------------------------------------------------------------
  MAIL = /[\p{L}\p{N}_.+-]+@[\p{L}\p{N}_-]+(?:\.[\p{L}\p{N}_-]+)+/

  # "name (at) web punkt de", "name [at] web [dot] de", "name at web.de",
  # "max punkt muster (at) web punkt de", "name @ web.de".
  DOT_WORD = "(?:\\.|#{SPACE}+(?:punkt|dot)#{SPACE}+|#{SPACE}*[(\\[{]#{SPACE}*(?:punkt|dot)#{SPACE}*[)\\]}]#{SPACE}*)".freeze
  OBFUSCATED_MAIL = /
    (?<![\p{L}\p{N}_.+-])
    [\p{L}\p{N}_+-]+(?:#{DOT_WORD}[\p{L}\p{N}_+-]+)*
    (?:
      #{SPACE}*[(\[{<]#{SPACE}*(?:at|ät|a)#{SPACE}*[)\]}>]#{SPACE}*
      | #{SPACE}+(?:at|ät)#{SPACE}+
      | #{SPACE}*@#{SPACE}+
      | #{SPACE}+@#{SPACE}*
    )
    \p{L}[\p{L}\p{N}-]*(?:#{DOT_WORD}\p{L}[\p{L}\p{N}-]*)*#{DOT_WORD}\p{L}{2,}
  /xi

  # ---- URL and handle ---------------------------------------------------
  # Short TLDs that are also German/English words ("Es", "It", "At") count
  # only in lower case, so a missing space after a full stop ("gut.Es geht")
  # is not read as an address.
  TLDS = "(?:de|com|org|net|eu|info|bayern|berlin|nrw|online|app|shop|city|stadt|biz|dev|cloud|xyz|site|koeln|hamburg|muenchen|(?-i:at|ch|it|es|me|us|co|io|tv|pl|fr|nl|be|li|lu|cz|dk|ru|uk))".freeze
  URL = %r{
    (?<![\p{L}\p{N}_])(?:(?:https?|ftp)://|www\.)\S+
    | (?<![\p{L}\p{N}_@.-])(?:[\p{L}\p{N}_-]+\.)+#{TLDS}(?![\p{L}\p{N}_-])(?::\d+)?(?:[/?\#]\S*)?
  }xi
  HANDLE = /(?<![\p{L}\p{N}_.@])@[\p{L}\p{N}_][\p{L}\p{N}_.]+/

  # ---- phone ------------------------------------------------------------
  # International (+49 ..., 0049 ..., +49 (0) 821 ...) or national (0821 ...,
  # (0821) ..., 0170/1234567, 0821 - 12 34 56, 08 21 12 34 56): at least 7
  # digits, 9 for the loosely spaced form.
  PHONE = %r{
    (?<!\d)
    (?:
      \(?(?:\+|00)#{SPACE}?\d[\d[:space:]/().–‑-]{6,}\d
      |
      \(?0\d{2,5}\)?#{SPACE}*[/–‑-]?#{SPACE}*\d[\d[:space:]/–‑-]{3,}\d
      |
      0(?:[[:space:]/–‑-]?\d){8,}
    )
    (?!\d)
  }x

  # ---- street + house number --------------------------------------------
  # Suffixes that are always a street ("Hauptstraße 12 Augsburg" is scrubbed
  # whatever follows the number) ...
  STREET_SUFFIX = "(?:stra(?:ß|ss)e|str\\.?|gasse|allee|damm|ufer|steig|stieg|pfad|chaussee|promenade|zeile)".freeze
  # ... and suffixes that are often an ordinary noun ("Parkplatz 2 ist zu
  # klein", "Radweg 3 Meter breit"): scrubbed only when the number is not
  # followed by a capitalised word or a measure, and not for generic nouns.
  AMBIGUOUS_SUFFIX = "(?:weg|platz|ring)".freeze
  # ", 86150" or ", 86150 Augsburg" right after a house number belongs to the address.
  POSTCODE = "(?:,?#{HSPACE}+\\d{5}(?!\\d)(?:#{HSPACE}+\\p{Lu}[\\p{L}-]+)?)?".freeze
  # 12, 3a, 12 a, 12-14, 12 / 14, Nr. 5, Hausnummer 5 (+ postcode and city)
  HOUSE_NUMBER = "(?:#{SPACE}*(?:Hausnummer|Hausnr\\.?|Nummer|Nr\\.?))?#{SPACE}*\\d{1,3}[a-zA-Z]?(?:#{SPACE}*[-–/]#{SPACE}*\\d{1,3}[a-zA-Z]?)?(?:#{HSPACE}[a-zA-Z](?![\\p{L}\\d]))?(?!\\d)#{POSTCODE}".freeze
  # Words that make a number a count or a measure, not a house number.
  MEASURE = "(?:Meter|m|km|cm|Kilometer|Minuten?|Min|Stunden?|Std|Sekunden?|Euro|€|Mal|Uhr|Grad|Prozent|%|Jahre|Jahren|Tage|Tagen|Wochen|Monate|Monaten|Personen|Leute|Leuten|Stück|Stk|Schritte)".freeze
  # The house number of an ambiguous street form: whole (atomic), and not
  # followed by a space plus a capitalised word or a measure ("Am Markt 3
  # Bänke mehr", "Bei der Post 5 Minuten warten").
  AMBIGUOUS_HOUSE_NUMBER = "(?>#{HOUSE_NUMBER})(?!#{HSPACE}+(?:\\p{Lu}|(?i:#{MEASURE})(?![\\p{L}])))(?![-–/]#{SPACE}*\\d)".freeze

  # "Hauptstraße 12", "Hauptstr. 12", "Bahnhofstraße 12-14", "Lindenstraße 5b"
  STREET_COMPOUND = /(?<![\p{L}])\p{L}[\p{L}-]*(?i:#{STREET_SUFFIX})#{HOUSE_NUMBER}/
  # "Kirchweg 5", "Schillerplatz 1", "Stadtring 20" (not "Parkplatz 2 ist zu klein")
  STREET_COMPOUND_AMBIGUOUS = /(?<![\p{L}])(?<word>\p{L}[\p{L}-]*(?i:#{AMBIGUOUS_SUFFIX}))#{AMBIGUOUS_HOUSE_NUMBER}/
  # Generic nouns ending in weg/platz: never a street (checked on the end of
  # the word, so "Kinderspielplatz" and "Fahrradweg" count too).
  NOT_A_STREET_ENDINGS = %w[
    spielplatz parkplatz sportplatz bolzplatz marktplatz dorfplatz festplatz stellplatz
    sitzplatz arbeitsplatz kitaplatz betreuungsplatz ausbildungsplatz
    radweg fußweg fussweg gehweg schulweg feldweg wanderweg waldweg umweg rundweg arbeitsweg
  ].freeze
  # "Berliner Straße 12", "Goethe Str. 3"
  STREET_SEPARATE = /
    (?<![\p{L}])(?!(?:Der|Die|Das|Ein|Eine|Kein|Keine|Dieser|Diese|Unser|Unsere|Mein|Meine)(?![\p{L}]))
    \p{Lu}[\p{L}-]+#{SPACE}+(?:Stra(?:ß|ss)e|Str\.|Allee|Gasse|Ufer)#{HOUSE_NUMBER}
  /x
  # "Kleiner Platz 3", "Alter Ring 7" (not "Der Weg 5 Minuten")
  STREET_SEPARATE_AMBIGUOUS = /
    (?<![\p{L}])(?!(?:Der|Die|Das|Ein|Eine|Kein|Keine|Dieser|Diese|Unser|Unsere|Mein|Meine)(?![\p{L}]))
    \p{Lu}[\p{L}-]+#{SPACE}+(?:Weg|Platz|Ring)#{AMBIGUOUS_HOUSE_NUMBER}
  /x
  # "Hausnummer 12 in der Bahnhofstr." (the whole phrase goes)
  HOUSE_NUMBER_FIRST = /
    (?<![\p{L}])(?:Hausnummer|Hausnr\.?|Haus-Nr\.?)#{HSPACE}*\d{1,3}[a-zA-Z]?
    #{HSPACE}+(?i:in|an|auf|bei|von)(?:#{HSPACE}+(?i:der|dem|den))?#{HSPACE}+
    (?:\p{L}[\p{L}-]*(?i:#{STREET_SUFFIX}|#{AMBIGUOUS_SUFFIX})|\p{Lu}[\p{L}-]+#{HSPACE}+(?:Stra(?:ß|ss)e|Str\.))
  /x
  # "Am Markt 3a", "An der alten Mühle 5", "Zum Löwen 2"
  STREET_PREPOSITION = /
    (?<![\p{L}])(?i:am|an[ ]der|an[ ]den|an[ ]dem|auf[ ]dem|auf[ ]der|im|in[ ]der|in[ ]den|zum|zur|beim|bei[ ]der|hinter[ ]dem|unter[ ]den|vor[ ]dem|über[ ]dem)
    #{SPACE}+(?:\p{L}+#{SPACE}+){0,2}?
    (?<noun>\p{Lu}[\p{L}-]+)#{AMBIGUOUS_HOUSE_NUMBER}
  /x
  # Places a number after them usually counts ("Am Bahnhof 2 fehlen
  # Aufzüge"): scrubbed only when the number ends the sentence or clause
  # ("Wir wohnen am Bahnhof 2."). "Markt" is not in the list: "Am Markt 3"
  # is a real address.
  PLACE_NOUNS = %w[
    Stadt Bahnhof Park Haltestelle Bushaltestelle Rathaus Schule Schulen Kirche Post Bücherei
    Bibliothek Spielplatz Kreuzung Ampel Dorf Zentrum Innenstadt Friedhof Schwimmbad Kita Gemeinde
  ].freeze
  CLAUSE_END = /\A#{HSPACE}*(?:[.,;:!?)]|\r?\n|\z)/
  # Nouns after "am/im/in der" that are a time or a measure, never a street
  # ("im Jahr 2026" has no house number anyway, "am Montag 12 Uhr" does).
  NOT_A_STREET = %w[
    Montag Dienstag Mittwoch Donnerstag Freitag Samstag Sonntag Wochenende
    Januar Februar März April Mai Juni Juli August September Oktober November Dezember
    Sommer Winter Frühling Herbst Jahr Jahre Monat Woche Tag Nacht Ferien Moment Alter
    Durchschnitt Schnitt Prinzip Vergleich Laufe Verlauf Fall Mittel Radius Umkreis
    Abstand Rahmen Klasse Phase Stufe Pause Zeit Nähe Umfeld Gespräch Gesamten
  ].freeze

  # ---- names ------------------------------------------------------------
  # Common nouns that follow a salutation or a first name without being part
  # of the name ("Familie Freizeit Angebote fehlen", "Familie Müller Kinder").
  NOT_A_NAME = %w[
    Freizeit Angebot Angebote Angebots Kind Kinder Kinderbetreuung Jugend Jugendliche Eltern Familien
    Menschen Leute Frauen Männer Senioren Spielplatz Spielplätze Stadt Stadtverwaltung Verwaltung
    Gemeinde Schule Schulen Kita Kitas Verkehr Bus Busse Bahn Radwege Parkplätze Sicherheit
    Beratung Hilfe Unterstützung Betreuung Zeit Zukunft Probleme Politik Sport Kultur Wohnen Wohnung
    Wohnungen Ärzte Arzt Sicherheit Treffpunkte Treffpunkt Veranstaltungen Aktivitäten Programm
  ].freeze
  # A capitalised word that is not one of those nouns.
  NAME_WORD_NS = "(?!(?:#{NOT_A_NAME.uniq.join('|')})(?![\\p{L}-]))#{NAME_WORD}".freeze
  # Name particles of surnames ("von der Leyen", "van den Berg").
  PARTICLE = "(?:(?:von|van|vom|zu|zur|zum|de|ten|ter)(?:#{HSPACE}+(?:der|den|dem|la|le))?)".freeze
  # One title: "Prof. " / "med. " / "Doktor " / "Professor "
  TITLE = "(?:(?:(?:Prof|Dr|Dipl|Ing|med|dent|rer|nat|habil|Mag|jur|phil)\\.|h\\.c\\.)#{HSPACE}*|(?:Doktor|Professor)#{HSPACE}+)".freeze
  # Roles named before a surname: "Frau Bürgermeisterin Weber".
  ROLE = "\\p{Lu}\\p{L}*(?:meister(?:in)?|rat|rätin|direktor(?:in)?|leiter(?:in)?|präsident(?:in)?|minister(?:in)?|sprecher(?:in)?|vorsitzende[rn]?|beauftragte[rn]?|chef(?:in)?|trainer(?:in)?|lehrer(?:in)?|pfarrer(?:in)?)(?![\\p{L}])".freeze
  INITIALS = "(?:\\p{Lu}\\.#{HSPACE}*)*".freeze

  SALUTATION_WORD = "(?:Herrn?|Frau|Fräulein|Familie|Frl\\.|Hrn?\\.|Fr\\.|Fam\\.)".freeze

  GREETING = "(?i:mit#{HSPACE}+(?:freundlichen|besten|herzlichen)#{HSPACE}+gr(?:ü|ue)(?:ß|ss)en|(?:(?:viele|beste|liebe|herzliche|freundliche)#{HSPACE}+)?(?:gr(?:ü|ue)(?:ß|ss)e|gruß|gruss)|mfg|lg|vg)".freeze
  INTRODUCTION = "(?i:ich#{HSPACE}+hei(?:ß|ss)e|mein#{HSPACE}+name#{HSPACE}+ist|(?:nach|vor)?name#{HSPACE}*:|unterschrift#{HSPACE}*:)".freeze
  # "Ich bin Anna": only with a listed first name ("ich bin Rentner" stays).
  SELF_INTRODUCTION = "(?i:ich#{HSPACE}+bin)".freeze

  class << self
    def scrub(text)
      text = normalize(text)
      changed = false
      rules.each do |rule|
        scrubbed = rule.call(text)
        changed ||= scrubbed != text
        text = scrubbed
      end
      Result.new(text: text, changed: changed)
    end

    # The first names of vornamen.txt, in file order, without duplicates.
    def first_names
      @first_names ||= File.readlines(NAMES_FILE, chomp: true, encoding: "UTF-8")
        .map(&:strip)
        .reject { |line| line.empty? || line.start_with?("#") }
        .uniq
        .freeze
    end

    private

    def normalize(text)
      text.to_s.scrub("").unicode_normalize(:nfc).gsub(INVISIBLE, "")
    end

    def rules
      @rules ||= [
        replace(IBAN),
        replace(MAIL),
        replace(OBFUSCATED_MAIL),
        replace(URL),
        replace(HANDLE),
        replace(PHONE),
        replace(HOUSE_NUMBER_FIRST),
        replace(STREET_COMPOUND),
        replace(STREET_SEPARATE),
        street_after_preposition,
        ambiguous_compound,
        replace(STREET_SEPARATE_AMBIGUOUS),
        replace(salutation),
        replace(bare_title),
        keep_lead(introduction),
        keep_lead(self_introduction),
        replace(first_name),
        keep_lead(sign_off_first_name),
        keep_lead(sign_off_last_word)
      ].freeze
    end

    def replace(regex)
      ->(text) { text.gsub(regex, PLACEHOLDER) }
    end

    # For rules that keep a leading trigger ("Viele Grüße ") and replace only
    # the named group `name`.
    def keep_lead(regex)
      ->(text) { text.gsub(regex) { "#{Regexp.last_match[:lead]}#{PLACEHOLDER}" } }
    end

    # "Kirchweg 5" yes, "Parkplatz 2" and "Radweg 3" no.
    def ambiguous_compound
      lambda do |text|
        text.gsub(STREET_COMPOUND_AMBIGUOUS) do
          match = Regexp.last_match
          generic_noun?(match[:word]) ? match[0] : PLACEHOLDER
        end
      end
    end

    def generic_noun?(word)
      NOT_A_STREET_ENDINGS.any? { |ending| word.downcase.end_with?(ending) }
    end

    def street_after_preposition
      lambda do |text|
        text.gsub(STREET_PREPOSITION) do
          match = Regexp.last_match
          noun = match[:noun]
          keep = NOT_A_STREET.include?(noun) || generic_noun?(noun) ||
            (PLACE_NOUNS.include?(noun) && !match.post_match.match?(CLAUSE_END))
          keep ? match[0] : PLACEHOLDER
        end
      end
    end

    # "Anna", "Hans-Peter": a listed first name, optionally joined by hyphen
    # to further capitalised parts.
    def first_name_token
      @first_name_token ||= begin
        names = first_names.sort_by { |name| -name.length }.map { |name| Regexp.escape(name) }
        "(?:#{names.join('|')})(?![\\p{L}])(?:-\\p{Lu}\\p{L}+)*"
      end
    end

    # What follows a salutation or title: listed first names, roles
    # ("Bürgermeisterin"), titles, initials, name particles, the surname, and
    # up to two more capitalised words (an unlisted first name before the
    # surname: "Frau Angela Merkel", or a second surname). The extra words
    # may cost a noun ("Herr Maier Stadtverwaltung"); a leaked surname costs more.
    def person_body
      "(?:(?:#{first_name_token}|#{ROLE})#{HSPACE}+|#{TITLE})*#{INITIALS}(?:#{PARTICLE}#{HSPACE}+)?#{NAME_WORD_NS}" \
        "(?:#{HSPACE}+(?:#{PARTICLE}#{HSPACE}+)?#{NAME_WORD_NS}){0,2}"
    end

    def salutation
      /(?<![\p{L}])#{SALUTATION_WORD}(?![\p{L}])#{HSPACE}*#{person_body}/
    end

    # "Dr. Schmidt" without Herr/Frau.
    def bare_title
      /(?<![\p{L}])(?:Prof|Dr)\.#{HSPACE}*#{person_body}/
    end

    # "Ich heiße Anna Berger", "Name: Maier"
    def introduction
      /(?<lead>(?<![\p{L}])#{INTRODUCTION}#{HSPACE}*)#{NAME_WORD}(?:#{HSPACE}+#{NAME_WORD}){0,2}/
    end

    # "Ich bin Anna"
    def self_introduction
      /(?<lead>(?<![\p{L}])#{SELF_INTRODUCTION}#{HSPACE}+)#{first_name_token}(?:#{HSPACE}+#{NAME_WORD})?/
    end

    # "Anna Berger", "Hans-Peter von der Leyen", "Anna Maria Schmidt"
    def first_name
      /(?<![\p{L}])(?:#{first_name_token}#{HSPACE}+)+(?:#{PARTICLE}#{HSPACE}+)?#{INITIALS}#{NAME_WORD_NS}/
    end

    # "Viele Grüße Anna" / "Mit freundlichen Grüßen\nAnna Berger"
    def sign_off_first_name
      /(?<lead>(?<![\p{L}])#{GREETING}[,.!]?#{SPACE}+)#{first_name_token}(?:#{HSPACE}+#{NAME_WORD})?/
    end

    # "Viele Grüße Müller" at the end of a line
    def sign_off_last_word
      /(?<lead>(?<![\p{L}])#{GREETING}[,.!]?#{SPACE}+)#{NAME_WORD}(?:#{HSPACE}+#{NAME_WORD})?(?=#{HSPACE}*(?:\r?\n|\z))/
    end
  end
end
