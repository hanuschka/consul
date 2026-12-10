# Page Boxen & Leihe: the loan figures of a year, the active loans and the
# organisation's requests. Each read is its own section: one failing call
# shows the unavailable hint and leaves the rest on the page. What can be
# asked for has a page of its own: a new box (new_order), a longer loan and
# the DHL return label of one loan (new_extension, new_return_label, both
# reached from the loan's row). Consul stores nothing of it; the shipper's
# address is typed in and goes to the platform only.
module Adm
  module MitmachboxInstance
    class BoxesController < BaseController
      YEARS = (2000..2100)
      YEARS_BACK = 3
      REQUEST_KINDS = %w[order extension].freeze
      # The platform reads exactly these keys of a request (BoxRequestsController
      # permits more, but status and operator note are the operator's).
      REQUEST_KEYS = {
        "order" => %w[quantity package wanted_from wanted_until delivery_address order_reference message],
        "extension" => %w[assignment_id wanted_until message]
      }.freeze
      SHIPPER_KEYS = %w[name1 name2 street house_number postal_code city email].freeze
      # The platform's limit of the second name line (ReturnLabel::NAME2_MAX).
      SHIPPER_NAME2_MAX = 50
      # A refusal of the typed address comes back as the form, not as a redirect:
      # the admin has to correct what they typed.
      SHIPPER_FORM_ERROR_CODES = %w[shipper_invalid dhl_rejected].freeze
      # The platform buys the label from DHL before it answers. A gateway that
      # gave up (or no answer at all) says nothing about whether it did.
      GATEWAY_STATUSES = [502, 503, 504].freeze

      def show
        load_boxes_page
      end

      def new_order; end

      # The loan is read for its box and period. One without an end cannot be
      # extended (the platform refuses it): back to the list with the reason.
      def new_extension
        load_loan(params[:assignment_id])
        return if helpers.mitmachbox_instance_ends_at(@loan)

        redirect_to adm_mitmachbox_boxes_path, alert: t("adm.projekts.mitmachbox.errors.loan_unbounded")
      end

      # The form is offered from the loan's row only where the platform will
      # accept it; on this page the platform's answer decides.
      def new_return_label
        load_loan(params[:assignment_id])
        @shipper_defaults = shipper_defaults
      end

      def create_request
        @request_kind = request_kind
        @request_values = request_values(@request_kind)
        mitmachbox_client.box_requests.create(@request_values.merge("kind" => @request_kind).symbolize_keys)

        redirect_to adm_mitmachbox_boxes_path, notice: t("adm.mitmachbox_instance.boxes.request.sent", email: current_user.email)
      rescue ::Mitmachbox::ValidationError => e
        @request_error = mitmachbox_error_message(e)
        if @request_kind == "extension"
          load_loan(@request_values["assignment_id"])
          render :new_extension, status: :unprocessable_entity
        else
          render :new_order, status: :unprocessable_entity
        end
      end

      def create_return_label
        mitmachbox_client.return_labels.create(params[:assignment_id], shipper: shipper_params)

        redirect_to adm_mitmachbox_boxes_path, notice: t("adm.mitmachbox_instance.boxes.return_label.created")
      rescue ::Mitmachbox::ValidationError => e
        raise unless SHIPPER_FORM_ERROR_CODES.include?(e.api_code)

        @shipper_form = shipper_form_state(e)
        load_loan(params[:assignment_id])
        render :new_return_label, status: :unprocessable_entity
      rescue ::Mitmachbox::Error => e
        raise unless return_label_maybe_created?(e)

        redirect_to adm_mitmachbox_boxes_path, alert: t("adm.projekts.mitmachbox.errors.return_label_maybe_created")
      end

      def return_label_pdf
        pdf = mitmachbox_client.return_labels.label_pdf(params[:assignment_id])

        send_data pdf, filename: "ruecksendeschein-#{label_serial}.pdf", type: "application/pdf", disposition: "attachment"
      end

      def return_label_qr
        png = mitmachbox_client.return_labels.qr_png(params[:assignment_id])

        send_data png, filename: "ruecksendeschein-#{label_serial}-qr.png", type: "image/png", disposition: "attachment"
      end

      private

        def load_boxes_page
          @year = year_param
          @years = year_links(@year)
          @summary = section_data { hash_of(mitmachbox_client.loan_summary.find(year: @year)) }
          @assignments = section_data do
            all_pages do |page, per_page|
              mitmachbox_client.assignments.list(status: "active", page:, per_page:)
            end
          end
          @requests = section_data do
            all_pages { |page, per_page| mitmachbox_client.box_requests.list(page:, per_page:) }
          end
        end

        # The one loan a form page is about. A failing read returns to the
        # list with the platform's reason (ErrorHandling).
        def load_loan(id)
          @loan = hash_of(mitmachbox_client.assignments.find(id))
        end

        # The year of ?year=, or the current one for anything that is not a
        # plain year (the platform answers 400 for those).
        def year_param
          value = params[:year]
          year = value.is_a?(String) ? Integer(value, 10, exception: false) : nil

          YEARS.cover?(year) ? year : current_year
        end

        def current_year
          ::Mitmachbox.time_zone.today.year
        end

        def year_links(selected)
          ((current_year - YEARS_BACK)..current_year).to_a.push(selected).uniq.sort
        end

        # First and last name when the account has both (the platform needs two
        # words), else the username; the organisation cut to the platform's limit.
        def shipper_defaults
          {
            "name1" => shipper_name,
            "name2" => Setting["org_name"].to_s.strip.first(SHIPPER_NAME2_MAX),
            "email" => current_user.email.to_s
          }
        end

        def shipper_name
          full_name = [current_user.first_name, current_user.last_name].map { |part| part.to_s.strip }
          full_name.all?(&:present?) ? full_name.join(" ") : current_user.username.to_s
        end

        # What the form of the refused loan shows again: the typed values, the
        # alert, the platform's messages per field (shipper_invalid) and DHL's
        # own messages (dhl_rejected). All plain text, escaped by the view.
        def shipper_form_state(error)
          details = hash_of(error.details)

          {
            assignment_id: params[:assignment_id].to_s,
            values: shipper_params,
            error: mitmachbox_error_message(error),
            field_errors: SHIPPER_KEYS.index_with { |key| detail_messages(details[key]) }.reject { |_key, messages| messages.empty? },
            messages: detail_messages(details["messages"])
          }
        end

        def detail_messages(value)
          Array.wrap(value).select { |entry| entry.is_a?(String) || entry.is_a?(Numeric) }
                           .map { |entry| entry.to_s.strip }.compact_blank
        end

        def request_kind
          kind = request_params["kind"]

          REQUEST_KINDS.include?(kind) ? kind : "order"
        end

        # The submitted fields of the kind, as strings; blank ones are left out.
        def request_values(kind)
          request_params.slice(*REQUEST_KEYS.fetch(kind)).transform_values { |value| value.to_s.strip }.compact_blank
        end

        def request_params
          raw = params[:box_request]

          raw.respond_to?(:permit) ? raw.permit(:kind, *REQUEST_KEYS.values.flatten.uniq).to_h : {}
        end

        def shipper_params
          raw = params[:shipper]
          return {} unless raw.respond_to?(:permit)

          raw.permit(*SHIPPER_KEYS).to_h.to_hash.transform_values { |value| value.to_s.strip }
        end

        # The request went out and no answer came, or a gateway answered for
        # the platform: the label may exist. A mapped code (dhl_unavailable)
        # is the platform's own answer and keeps its text.
        def return_label_maybe_created?(error)
          return true if error.is_a?(::Mitmachbox::ConnectionError)

          error.is_a?(::Mitmachbox::ApiError) &&
            GATEWAY_STATUSES.include?(error.http_status.to_i) &&
            !API_ERROR_MESSAGE_KEYS.key?(error.api_code)
        end

        # The serial of the box the label belongs to, for the file name: the
        # platform's own name for it is not passed on with the bytes. Only
        # letters, digits and dashes stay; without a serial the loan's id.
        def label_serial
          device = hash_of(hash_of(section_data { mitmachbox_client.assignments.find(params[:assignment_id]) })["device"])
          serial = device["serial"].to_s.gsub(/[^A-Za-z0-9_-]/, "")

          serial.presence || params[:assignment_id].to_s
        end

        def mitmachbox_instance_error_redirect_path
          adm_mitmachbox_boxes_path
        end
    end
  end
end
