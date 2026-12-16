# Tab Dauertafel: the organisation's fixed plate for all Mitmachbox
# participations, designed (style, brand colours, Kopfzeile, Claim, pictures)
# or uploaded as a finished PDF, with its preview, the print file and the
# template for agencies. The platform renders, checks and stores; Consul edits
# and passes the files on. Deleting the whole Dauertafel stays on the
# platform (it answers 403 to the integration).
module Adm
  module MitmachboxInstance
    class DauertafelController < BaseController
      SOURCES = %w[design upload].freeze
      FORM_KEYS = %w[template kopfzeile claim primary secondary].freeze
      CONTENT_KEYS = %w[kopfzeile claim].freeze
      ASSET_ROLES = %w[logo image strip_logo].freeze
      # The platform takes these (AssetFileChecks); anything else is refused
      # here before it is sent.
      ASSET_EXTENSIONS = %w[.png .jpg .jpeg .svg].freeze
      ASSET_MAX_BYTES = 10.megabytes
      # TafelUploadCheck::MAX_BYTES on the platform.
      UPLOAD_MAX_BYTES = 50.megabytes
      # What a browser declares for a PDF; a blank or generic type (a system
      # that knows no PDF reader) is judged by the extension alone.
      PDF_CONTENT_TYPES = ["application/pdf", "application/x-pdf", "application/octet-stream", ""].freeze
      # TafelDesign::MAX_STRIP_LOGOS, when the payload carries no limit.
      FALLBACK_STRIP_LOGOS = 4
      # The check runs up to 110 s before the platform answers. No answer, or
      # a gateway that gave up, says nothing about whether the plate was stored.
      UPLOAD_LOST_STATUSES = [502, 504].freeze

      # Style keys as the platform names them (TafelTemplates::PLATE_READY).
      STYLE_KEY = /\A[a-z_]+\z/

      helper_method :dauertafel_limit, :dauertafel_strip_limit, :dauertafel_design_template?,
                    :dauertafel_asset_groups, :dauertafel_preview_version, :dauertafel_card_version,
                    :dauertafel_frame_styles

      def show
        load_dauertafel_page
      end

      # Saves style, brand colours and texts in one PUT; with `source` alone it
      # switches what the plate is made of. A refusal (422) renders the tab
      # again with the typed values and the platform's reasons.
      def update
        return switch_source if params.key?(:source)

        @form = form_params
        plate = hash_of(mitmachbox_client.dauertafel.find)
        mitmachbox_client.dauertafel.update(design_attributes(plate, @form))

        redirect_to adm_mitmachbox_dauertafel_path, notice: t("adm.mitmachbox_instance.dauertafel.saved")
      rescue ::Mitmachbox::ValidationError => e
        load_dauertafel_page(form: @form, failure: failure_lines(e))
        render :show, status: :unprocessable_entity
      end

      # A finished plate PDF for the platform's check (up to 110 s, the client
      # waits UPLOAD_READ_TIMEOUT). A file that is no PDF never leaves Consul.
      def upload
        file = params[:file]
        problem = upload_problem(file)

        if problem
          flash.now[:alert] = problem
          load_dauertafel_page(source: "upload")
          render :show, status: :unprocessable_entity and return
        end

        file.tempfile.rewind
        mitmachbox_client.dauertafel.upload_plate(file: file.tempfile, filename: file.original_filename.to_s)

        redirect_to adm_mitmachbox_dauertafel_path
      rescue ::Mitmachbox::Error => e
        raise unless upload_lost?(e)

        redirect_to adm_mitmachbox_dauertafel_path, alert: t("adm.mitmachbox_instance.dauertafel.upload.lost")
      end

      # The platform prints the design again; style, colours and texts stay.
      def delete_upload
        mitmachbox_client.dauertafel.delete_plate_upload

        redirect_to adm_mitmachbox_dauertafel_path, notice: t("adm.mitmachbox_instance.dauertafel.saved")
      end

      # Uploads a picture and puts it into the design at once, as the native
      # page does: a new logo or picture replaces the old one (which is then
      # removed, it counts against the platform's six files), a strip logo is
      # added to the strip. A design that does not take the file has it
      # removed again.
      def upload_asset
        file = params[:file]
        role = params[:role].to_s
        plate = hash_of(mitmachbox_client.dauertafel.find)

        problem = asset_problem(file, role, plate)
        redirect_to adm_mitmachbox_dauertafel_path, alert: problem and return if problem

        width, height = asset_size(file)
        file.tempfile.rewind
        answer = mitmachbox_client.dauertafel.upload_asset(
          file: file.tempfile, filename: file.original_filename.to_s, role: role, width: width, height: height
        )
        place_asset(plate, role, hash_of(answer)["asset_id"])

        redirect_to adm_mitmachbox_dauertafel_path, notice: t("adm.projekts.phases.mitmachbox_tafel.assets.uploaded")
      end

      # Out of the design first (a design pointing to a deleted file cannot be
      # printed), then the file itself.
      def delete_asset
        asset_id = Integer(params[:id], 10)
        plate = hash_of(mitmachbox_client.dauertafel.find)
        design = design_ids(plate)

        if design[:template] && asset_used?(design, asset_id)
          mitmachbox_client.dauertafel.update(design: design_payload(design, without: asset_id))
        end
        begin
          mitmachbox_client.dauertafel.delete_asset(asset_id)
        rescue ::Mitmachbox::NotFoundError
          # Gone already: the design no longer points to it either.
        end

        redirect_to adm_mitmachbox_dauertafel_path, notice: t("adm.projekts.phases.mitmachbox_tafel.assets.removed")
      end

      # The print file: the platform counts the download as the plate's print.
      def plate_pdf
        pdf = mitmachbox_client.dauertafel.plate_pdf

        send_data pdf, filename: "dauertafel-platte.pdf", type: "application/pdf", disposition: "attachment"
      end

      def template_pdf
        pdf = mitmachbox_client.dauertafel.template_pdf

        send_data pdf, filename: "dauertafel-vorlage.pdf", type: "application/pdf", disposition: "attachment"
      end

      # The picture the <img> of the tab loads; never counts as a print. No
      # Dauertafel is a 404, any other failure a 503, both without a body, so
      # the <img> fails and the tab shows its fallback text.
      def preview
        png = mitmachbox_client.dauertafel.plate_png
        return head :service_unavailable if png.blank?

        send_data png, type: "image/png", disposition: "inline"
      rescue ::Mitmachbox::NotFoundError
        head :not_found
      rescue ::Mitmachbox::Error
        head :service_unavailable
      end

      # One style card of the Stil section. The platform caches the card per
      # saved state; the page asks with that state as cache buster (v), so the
      # browser may keep it.
      def style_preview
        style = params[:style].to_s
        return head :not_found unless style.match?(STYLE_KEY)

        png = mitmachbox_client.dauertafel.style_png(style)
        return head :service_unavailable if png.blank?

        expires_in 1.hour, public: false
        send_data png, type: "image/png", disposition: "inline"
      rescue ::Mitmachbox::NotFoundError
        head :not_found
      rescue ::Mitmachbox::Error
        head :service_unavailable
      end

      private

        def load_dauertafel_page(form: nil, failure: nil, source: nil)
          loaded = section_data { { "plate" => mitmachbox_client.dauertafel.find } }
          @dauertafel_unavailable = loaded.nil?
          return if @dauertafel_unavailable

          @dauertafel = loaded["plate"].is_a?(Hash) ? loaded["plate"] : nil
          @options = dauertafel_options
          @source = shown_source(source)
          @form = form || form_from_plate
          @failure = failure
        end

        # The payload carries the options (style_directions, limits); without
        # a Dauertafel they are read on their own. A failed read leaves the
        # form without templates and limits.
        def dauertafel_options
          return @dauertafel if @dauertafel && @dauertafel["style_directions"].is_a?(Array)

          hash_of(section_data { mitmachbox_client.dauertafel.options })
        end

        # The chosen view (?source=, before a plate is uploaded), else the
        # saved source, else the design.
        def shown_source(override)
          candidates = [override, params[:source], hash_of(@dauertafel)["source"]]

          candidates.find { |value| SOURCES.include?(value) } || "design"
        end

        def form_from_plate
          plate = @dauertafel || ::Mitmachbox::DauertafelDefaults.new(options: @options).call
          design = hash_of(plate["design"])
          colors = hash_of(plate["brand_colors"])
          content = hash_of(plate["content"])

          {
            "template" => text_of(design["template"]),
            "primary" => text_of(colors["primary"]),
            "secondary" => text_of(colors["secondary"]),
            "kopfzeile" => text_of(content["kopfzeile"]),
            "claim" => text_of(content["claim"])
          }
        end

        def text_of(value)
          value.is_a?(String) || value.is_a?(Numeric) ? value.to_s : ""
        end

        # The typed values as strings; the texts only when the form had them
        # (an uploaded plate has no text fields).
        def form_params
          raw = params[:dauertafel]
          raw = raw.respond_to?(:permit) ? raw.permit(*FORM_KEYS).to_h : {}

          raw.slice(*FORM_KEYS).transform_values { |value| value.to_s.strip }
        end

        # The design is replaced as a whole on the platform, so the pictures
        # of the saved design are carried over. A blank colour pair clears the
        # brand colours; a half-filled one goes for the platform to refuse.
        def design_attributes(plate, form)
          ids = design_ids(plate).merge(template: form["template"].to_s)
          attributes = { design: design_payload(ids) }

          primary = form["primary"].to_s
          secondary = form["secondary"].to_s
          attributes[:brand_colors] =
            primary.blank? && secondary.blank? ? nil : { primary: primary, secondary: secondary.presence }

          content = form.slice(*CONTENT_KEYS)
          attributes[:content] = content.symbolize_keys if content.any?
          attributes
        end

        def switch_source
          source = params[:source].to_s
          return redirect_to(adm_mitmachbox_dauertafel_path) unless SOURCES.include?(source)

          plate = hash_of(mitmachbox_client.dauertafel.find)
          if plate.empty? || plate["source"] == source || (source == "upload" && !plate["plate_upload"].is_a?(Hash))
            return redirect_to(adm_mitmachbox_dauertafel_path(source: source))
          end

          mitmachbox_client.dauertafel.update(source: source)
          redirect_to adm_mitmachbox_dauertafel_path, notice: t("adm.mitmachbox_instance.dauertafel.saved")
        end

        # The template and the picture ids of the saved design, read tolerantly.
        def design_ids(plate)
          design = hash_of(hash_of(plate)["design"])
          template = design["template"]

          {
            template: template.is_a?(String) && template.present? ? template : nil,
            logo_asset_id: design["logo_asset_id"].is_a?(Integer) ? design["logo_asset_id"] : nil,
            image_asset_id: design["image_asset_id"].is_a?(Integer) ? design["image_asset_id"] : nil,
            strip_logo_asset_ids: Array.wrap(design["strip_logo_asset_ids"]).grep(Integer)
          }
        end

        # The shape the platform's PUT takes (TafelDesign.sanitize): only set
        # ids, no empty strip.
        def design_payload(ids, without: nil)
          payload = { template: ids[:template] }
          %i[logo_asset_id image_asset_id].each do |key|
            payload[key] = ids[key] if ids[key] && ids[key] != without
          end
          strip = ids[:strip_logo_asset_ids] - [without]
          payload[:strip_logo_asset_ids] = strip if strip.any?
          payload
        end

        def asset_used?(ids, asset_id)
          ids[:logo_asset_id] == asset_id || ids[:image_asset_id] == asset_id ||
            ids[:strip_logo_asset_ids].include?(asset_id)
        end

        # The German reason a file is not sent, nil when it may go.
        def upload_problem(file)
          scope = "adm.projekts.phases.mitmachbox_tafel.upload"
          return t("#{scope}.wrong_type") unless pdf_file?(file)

          t("#{scope}.too_big") if file.size > UPLOAD_MAX_BYTES
        end

        def pdf_file?(file)
          return false unless file.respond_to?(:original_filename) && file.respond_to?(:tempfile)

          File.extname(file.original_filename.to_s).casecmp?(".pdf") &&
            PDF_CONTENT_TYPES.include?(file.content_type.to_s.downcase)
        end

        def upload_lost?(error)
          error.is_a?(::Mitmachbox::ConnectionError) ||
            (error.is_a?(::Mitmachbox::ApiError) && UPLOAD_LOST_STATUSES.include?(error.http_status.to_i) &&
             !API_ERROR_MESSAGE_KEYS.key?(error.api_code))
        end

        def asset_problem(file, role, plate)
          return t("adm.projekts.mitmachbox.errors.generic") unless ASSET_ROLES.include?(role)
          return t("adm.mitmachbox_instance.dauertafel.assets.wrong_type") unless image_file?(file)
          return t("adm.projekts.phases.mitmachbox_tafel.assets.too_large") if file.size > ASSET_MAX_BYTES
          return t("adm.mitmachbox_instance.dauertafel.assets.save_first") if design_ids(plate)[:template].nil?

          t("adm.projekts.mitmachbox.errors.too_many_files") if role == "strip_logo" && dauertafel_strip_full?(plate)
        end

        def image_file?(file)
          file.respond_to?(:original_filename) && file.respond_to?(:tempfile) &&
            ASSET_EXTENSIONS.include?(File.extname(file.original_filename.to_s).downcase)
        end

        # The browser's pixel size for the platform's print warning; none for
        # a vector file.
        def asset_size(file)
          return ::Mitmachbox::ImageSize::NONE if File.extname(file.original_filename.to_s).casecmp?(".svg")

          ::Mitmachbox::ImageSize.of_path(file.tempfile.path)
        end

        def place_asset(plate, role, asset_id)
          return unless asset_id.is_a?(Integer)

          ids = design_ids(plate)
          replaced = role == "strip_logo" ? nil : ids[:"#{role}_asset_id"]
          placed = if role == "strip_logo"
                     ids.merge(strip_logo_asset_ids: ids[:strip_logo_asset_ids] + [asset_id])
                   else
                     ids.merge("#{role}_asset_id": asset_id)
                   end

          begin
            mitmachbox_client.dauertafel.update(design: design_payload(placed))
          rescue ::Mitmachbox::Error => e
            # Only a refusal says the plate does not reference the new picture.
            # After a lost connection or a 5xx the update may have been
            # applied, and removing the picture would break the plate.
            remove_quietly(asset_id) if update_refused?(e)
            raise
          end

          remove_quietly(replaced) if replaced && replaced != asset_id
        end

        # The platform answered and said no (a validation, a missing record or
        # any other 4xx): nothing was changed.
        def update_refused?(error)
          return false if error.is_a?(::Mitmachbox::ConnectionError)

          error.is_a?(::Mitmachbox::ValidationError) || error.is_a?(::Mitmachbox::NotFoundError) ||
            (400..499).cover?(error.http_status.to_i)
        end

        # A file left over only takes a place; its removal may fail.
        def remove_quietly(asset_id)
          mitmachbox_client.dauertafel.delete_asset(asset_id)
        rescue ::Mitmachbox::Error => e
          Rails.logger.warn("[Mitmachbox] Dauertafel picture #{asset_id} not removed: #{e.class}")
        end

        # The heading and the platform's reasons (German lines) as a list.
        def failure_lines(error)
          reasons = mitmachbox_detail_list(error, "errors", quote: false)
          return [mitmachbox_error_message(error)] if reasons.empty?

          heading = if error.api_code == "dauertafel_invalid"
                      t("adm.projekts.mitmachbox.errors.dauertafel_invalid_plain")
                    else
                      mitmachbox_error_message(error)
                    end
          [heading, *reasons]
        end

        # A positive whole number of the limits in the options, nil for
        # anything else (no maxlength then).
        def dauertafel_limit(key)
          positive_limit(hash_of(@options)["limits"], key)
        end

        # How many logos the strip of the Dauertafel (a payload) takes.
        def dauertafel_strip_limit(plate)
          positive_limit(hash_of(plate)["limits"], "strip_logos") || FALLBACK_STRIP_LOGOS
        end

        def dauertafel_strip_full?(plate)
          design_ids(plate)[:strip_logo_asset_ids].size >= dauertafel_strip_limit(plate)
        end

        def positive_limit(limits, key)
          value = limits.is_a?(Hash) ? limits[key] : nil

          value if value.is_a?(Integer) && value.positive?
        end

        def dauertafel_design_template?(plate)
          design_ids(plate)[:template].present?
        end

        # The asset ids of the pictures by their use in the design, and the
        # stored files the design does not use (they count against the
        # platform's six files and can be removed).
        def dauertafel_asset_groups(plate)
          ids = design_ids(plate)
          used = [ids[:logo_asset_id], ids[:image_asset_id], *ids[:strip_logo_asset_ids]].compact
          stored = hash_of(hash_of(plate)["assets"]).keys.filter_map { |key| Integer(key.to_s, 10, exception: false) }

          {
            logo: Array(ids[:logo_asset_id]),
            image: Array(ids[:image_asset_id]),
            strip_logo: ids[:strip_logo_asset_ids],
            unused: stored - used
          }
        end

        # What the style cards show besides the style: saved colours, texts,
        # pictures. A save of any of them loads new cards.
        def dauertafel_card_version(plate)
          shown = plate.slice("brand_colors", "content", "assets")
                       .merge("design" => hash_of(plate["design"]).except("template"))
          Digest::SHA256.hexdigest(shown.to_json).first(16)
        end

        # [frame style, image style] of the preview and the style cards, drawn
        # like the Tafel tab of a phase: a designed plate comes with its bleed,
        # an uploaded one is shown as it is.
        def dauertafel_frame_styles(uploaded: false)
          Adm::Projekts::MitmachboxTafelActions.frame_styles(hash_of(@options)["geometry"], uploaded: uploaded)
        end

        # The platform's updated_at when it sends one; else a digest of what
        # the plate shows, so a save loads the new preview.
        def dauertafel_preview_version(plate)
          updated_at = plate["updated_at"]
          return updated_at.to_s if updated_at.is_a?(String) && updated_at.present?

          shown = plate.slice("source", "design", "brand_colors", "content", "assets", "plate_upload")
          Digest::SHA256.hexdigest(shown.to_json).first(16)
        end

        def mitmachbox_instance_error_redirect_path
          adm_mitmachbox_dauertafel_path
        end
    end
  end
end
