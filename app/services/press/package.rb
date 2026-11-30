require "stringio"

# The two downloads of the tab „Presse & Veröffentlichung“ that bundle several
# files into a ZIP:
#
#   social  the available square PNGs of Press::Graphics::SOCIAL
#   press   pressemitteilung.docx and amtsblatt.docx (only the drafted texts),
#           infografik.png, infografik-graustufen.png, pressefoto.png (only
#           with a selected Mitmachbox phase that has a platform project) and
#           bildunterschrift.txt
#
# Everything is rendered one after the other in the request. A part that
# cannot be made (Chrome down, a text that does not fit, the platform not
# answering) is left out and named in Result#missing; the ZIP then carries a
# fehlt.txt with the same names. A graphic that is simply not available (no
# saved figure yet) is not offered and not missing. After a renderer timeout
# no further graphic is rendered (Chrome evidently hangs), so the request
# waits for roughly one deadline; the remaining ones are named missing.
#
# Result#data is the ZIP's bytes, nil when there is nothing to put in (the
# caption alone is no package).
class Press::Package
  Result = Struct.new(:data, :filename, :missing)

  SCOPE = "adm.projekts.projekts.press".freeze
  PRESS_PHOTO_VARIANT = "pressefoto".freeze
  DOCX_ENTRIES = { "press_release" => "pressemitteilung.docx", "amtsblatt" => "amtsblatt.docx" }.freeze
  PRESS_PNG_NAMES = { "infografik" => "infografik.png", "infografik_grau" => "infografik-graustufen.png" }.freeze

  # One file of the ZIP: PNG and DOCX are stored (they are compressed
  # already), text is deflated.
  Entry = Struct.new(:name, :data, :stored)

  def initialize(projekt, content:, graphics: nil, acting_user: nil)
    @projekt = projekt
    @content = content
    @graphics = graphics || Press::Graphics.new(projekt, content: content)
    @acting_user = acting_user
  end

  def social
    @entries = []
    @missing = []
    render_variants(Press::Graphics::SOCIAL)

    result("social-media")
  end

  def press
    @entries = []
    @missing = []
    add_texts
    render_variants(Press::Graphics::PRESS)
    add_press_photo
    add_caption if @entries.any?

    result("pressepaket")
  end

  private

    def result(stem)
      filename = "#{stem}-#{@graphics.slug}-#{Date.current.iso8601}.zip"
      return Result.new(nil, filename, @missing) if @entries.empty?

      add_missing_list
      Result.new(zip, filename, @missing)
    end

    def zip
      buffer = Zip::OutputStream.write_buffer(StringIO.new) do |stream|
        @entries.each do |entry|
          if entry.stored
            stream.put_next_entry(entry.name, "", Zip::ExtraField.new, Zip::Entry::STORED)
          else
            stream.put_next_entry(entry.name)
          end
          stream.write(entry.data)
        end
      end

      buffer.string
    end

    def add(name, data, stored: true)
      @entries << Entry.new(name, data, stored)
    end

    def render_variants(variants)
      chrome_hangs = false

      @graphics.entries(variants).each do |entry|
        next unless entry["available"]

        variant = entry["variant"]
        if chrome_hangs
          @missing << variant_label(variant)
          next
        end

        begin
          add(entry_name(variant), @graphics.png(variant))
        rescue Press::Graphics::RendererUnavailable => e
          chrome_hangs = e.timeout?
          @missing << variant_label(variant)
        rescue Press::Graphics::Overflow, Press::Graphics::Unavailable
          @missing << variant_label(variant)
        end
      end
    end

    # Social: the graphic's own filename; press: the fixed names of the package.
    def entry_name(variant)
      PRESS_PNG_NAMES.fetch(variant) { @graphics.filename(variant) }
    end

    def variant_label(variant)
      group = Press::Graphics::PRESS.include?(variant) ? "press" : "graphics"
      I18n.t("#{SCOPE}.#{group}.variants.#{variant}", locale: :de)
    end

    def add_texts
      DOCX_ENTRIES.each do |kind, name|
        text = @content.text(kind)
        next if text.blank?

        add(name, Press::Docx.call(kind: kind, projekt: @projekt, text: text))
      end
    end

    def add_caption
      caption = [@graphics.caption, @graphics.credit].compact.join("\n\n")

      add("bildunterschrift.txt", "#{caption}\n", stored: false)
    end

    def add_missing_list
      return if @missing.empty?

      line = I18n.t("#{SCOPE}.press.missing", names: @missing.join(", "), locale: :de)
      add("fehlt.txt", "#{line}\n", stored: false)
    end

    # The platform's press photo of the first selected Mitmachbox phase whose
    # survey has a platform project and that delivers it. Nothing to ask (no
    # such phase, platform not configured, no project) leaves it out silently;
    # when the platform was asked and did not deliver, it is named missing.
    def add_press_photo
      return unless Mitmachbox.configured?

      phases = Array(@content.selected_phases).select do |phase|
        phase.is_a?(ProjektPhase::MitmachboxPhase) && phase.remote_survey_created?
      end
      return if phases.empty?

      photo, asked = fetch_press_photo(Mitmachbox::Client.new(acting_user: @acting_user), phases)
      if photo
        add("pressefoto.png", photo)
      elsif asked
        @missing << I18n.t("#{SCOPE}.press.photo", locale: :de)
      end
    end

    # [bytes or nil, whether the platform was asked at all]. A refusal moves on
    # to the next phase; once the platform is unreachable no further phase is
    # asked (each attempt would wait out the client's timeouts).
    def fetch_press_photo(client, phases)
      asked = false
      seen = []

      phases.each do |phase|
        project_id = platform_project_id(client, phase)
        next if project_id.blank? || seen.include?(project_id)

        seen << project_id
        asked = true
        photo = client.project_results.social_graphic_png(project_id, PRESS_PHOTO_VARIANT, backdrop: nil)
        return [photo, true] if photo.is_a?(String) && photo.present?
      rescue Mitmachbox::ConnectionError => e
        Rails.logger.warn("[Press] Platform unreachable fetching the press photo: #{e.class}")
        return [nil, true]
      rescue Mitmachbox::Error => e
        Rails.logger.warn("[Press] Press photo of phase ##{phase.id} not fetched: #{e.class}")
        asked = true
      end

      [nil, asked]
    end

    def platform_project_id(client, phase)
      survey = client.surveys.find(phase.mitmachbox_survey_id)
      project = survey.is_a?(Hash) ? survey["project"] : nil

      project.is_a?(Hash) ? project["id"] : nil
    end
end
