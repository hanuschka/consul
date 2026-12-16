require "mitmachbox/error"

class Mitmachbox::Client
  include HTTParty

  open_timeout 5
  read_timeout 15
  # Net::HTTP repeats a GET, PUT or DELETE once on its own after a timeout:
  # a hanging platform then holds a thread twice as long, and a repeated
  # DELETE answers 404 although the first one went through.
  default_options[:max_retries] = 0

  # The platform checks an uploaded PDF before it answers, which can take up to
  # 110 seconds.
  UPLOAD_READ_TIMEOUT = 120
  # The platform waits up to 45 seconds for Chrome and then runs Ghostscript
  # before it answers a board or foil file.
  DOWNLOAD_READ_TIMEOUT = 90
  MUTATING_VERBS = [:post, :patch, :put, :delete].freeze
  NETWORK_ERRORS = [
    Timeout::Error,
    Net::OpenTimeout,
    Net::ReadTimeout,
    Errno::ECONNREFUSED,
    Errno::ECONNRESET,
    Errno::EHOSTUNREACH,
    SocketError,
    OpenSSL::SSL::SSLError
  ].freeze

  # open_timeout/read_timeout replace the class's 5 and 15 seconds for every
  # call of this client (the citizen page asks with short ones); a read_timeout
  # given to a single call still wins.
  def initialize(acting_user: nil, anonymous: false, open_timeout: nil, read_timeout: nil)
    @acting_user = acting_user
    @anonymous = anonymous
    @open_timeout = open_timeout
    @read_timeout = read_timeout
  end

  def surveys
    @surveys ||= Mitmachbox::Resources::Surveys.new(self)
  end

  def versions
    @versions ||= Mitmachbox::Resources::Versions.new(self)
  end

  def translations
    @translations ||= Mitmachbox::Resources::Translations.new(self)
  end

  def questions
    @questions ||= Mitmachbox::Resources::Questions.new(self)
  end

  def options
    @options ||= Mitmachbox::Resources::Options.new(self)
  end

  def assignments
    @assignments ||= Mitmachbox::Resources::Assignments.new(self)
  end

  def deployments
    @deployments ||= Mitmachbox::Resources::Deployments.new(self)
  end

  def responses
    @responses ||= Mitmachbox::Resources::Responses.new(self)
  end

  def results
    @results ||= Mitmachbox::Resources::Results.new(self)
  end

  def reports
    @reports ||= Mitmachbox::Resources::Reports.new(self)
  end

  def open_answers
    @open_answers ||= Mitmachbox::Resources::OpenAnswers.new(self)
  end

  def suspicious_responses
    @suspicious_responses ||= Mitmachbox::Resources::SuspiciousResponses.new(self)
  end

  def preview_links
    @preview_links ||= Mitmachbox::Resources::PreviewLinks.new(self)
  end

  def access_codes
    @access_codes ||= Mitmachbox::Resources::AccessCodes.new(self)
  end

  def projects
    @projects ||= Mitmachbox::Resources::Projects.new(self)
  end

  def project_results
    @project_results ||= Mitmachbox::Resources::ProjectResults.new(self)
  end

  def print_orders
    @print_orders ||= Mitmachbox::Resources::PrintOrders.new(self)
  end

  def running_surveys
    @running_surveys ||= Mitmachbox::Resources::RunningSurveys.new(self)
  end

  def response_activity
    @response_activity ||= Mitmachbox::Resources::ResponseActivity.new(self)
  end

  def alerts
    @alerts ||= Mitmachbox::Resources::Alerts.new(self)
  end

  def loan_summary
    @loan_summary ||= Mitmachbox::Resources::LoanSummary.new(self)
  end

  def box_requests
    @box_requests ||= Mitmachbox::Resources::BoxRequests.new(self)
  end

  def return_labels
    @return_labels ||= Mitmachbox::Resources::ReturnLabels.new(self)
  end

  def dauertafel
    @dauertafel ||= Mitmachbox::Resources::Dauertafel.new(self)
  end

  def notification_settings
    @notification_settings ||= Mitmachbox::Resources::NotificationSettings.new(self)
  end

  def windows
    @windows ||= Mitmachbox::Resources::Windows.new(self)
  end

  def wifi_networks
    @wifi_networks ||= Mitmachbox::Resources::WifiNetworks.new(self)
  end

  # acting: true sends the acting headers on a read too, for the calls the
  # platform answers per Consul admin (GET /membership). It needs an acting
  # user, as a write does.
  def get(path, query: nil, acting: false)
    perform(:get, path, query:, acting:)
  end

  # read_timeout overrides the default for a file the platform renders first.
  def get_raw(path, query: nil, read_timeout: nil, acting: false)
    perform(:get, path, query:, raw: true, read_timeout:, acting:)
  end

  # read_timeout overrides the default for a call the platform answers only
  # after rendering a file (the print order).
  def post(path, body: nil, read_timeout: nil)
    perform(:post, path, body:, read_timeout:)
  end

  def patch(path, body: nil)
    perform(:patch, path, body:)
  end

  def put(path, body: nil)
    perform(:put, path, body:)
  end

  def delete(path)
    perform(:delete, path)
  end

  # Posts a file (plus optional plain fields) as multipart/form-data. `file` is
  # any readable IO; it is copied to a tempfile because HTTParty names the part
  # after the file's path and needs the extension for the type.
  def post_multipart(path, file:, filename:, content_type:, fields: {})
    upload = build_upload(file, filename:, content_type:)

    begin
      perform(:post, path, multipart: fields.merge(file: upload))
    ensure
      upload.close!
    end
  end

  private

    def perform(verb, path, query: nil, body: nil, raw: false, multipart: nil, read_timeout: nil, acting: false)
      ensure_acting_user!(verb, path, acting:)

      response = execute(verb, path, query:, body:, multipart:, read_timeout:, acting:)

      if response.code == 401
        Mitmachbox::TokenProvider.invalidate!
        response = execute(verb, path, query:, body:, multipart:, read_timeout:, acting:)
      end

      handle_response(response, context: path, raw:)
    rescue *NETWORK_ERRORS => e
      Mitmachbox::ErrorReporter.report_exception(e, context: path)

      raise Mitmachbox::ConnectionError, "Mitmachbox request failed: #{e.class}"
    end

    def execute(verb, path, query:, body:, multipart: nil, read_timeout: nil, acting: false)
      request_options = { headers: headers_for(verb, json: multipart.nil?, acting:) }
      request_options[:query] = query if query.present?
      request_options[:body] = body.to_json unless body.nil?
      request_options[:open_timeout] = @open_timeout if @open_timeout
      read_timeout ||= @read_timeout
      request_options[:read_timeout] = read_timeout if read_timeout

      if multipart
        # HTTParty writes the multipart boundary only when Content-Type is left
        # to it. Rewound per attempt: the 401 retry would otherwise post an
        # exhausted handle as an empty file.
        multipart.each_value { |value| value.rewind if value.respond_to?(:rewind) }

        request_options[:body] = multipart
        request_options[:multipart] = true
        request_options[:read_timeout] = UPLOAD_READ_TIMEOUT
      end

      self.class.public_send(verb, url_for(path), **request_options)
    end

    def handle_response(response, context:, raw:)
      if response.success?
        raw ? response.body : response.parsed_response
      else
        Mitmachbox::ErrorReporter.report_error(response, context:)

        raise Mitmachbox::Error.from_response(response)
      end
    end

    def url_for(path)
      "#{Mitmachbox.base_url}/api/manage/v1/orgs/#{Mitmachbox.org_id}#{path}"
    end

    def headers_for(verb, json: true, acting: false)
      headers = {
        "Authorization" => "Bearer #{Mitmachbox::TokenProvider.access_token}",
        "Accept" => "application/json"
      }

      headers["Content-Type"] = "application/json" if mutating?(verb) && json
      return headers unless acting || (mutating?(verb) && !@anonymous)

      headers["X-Acting-External-Id"] = @acting_user.id.to_s
      headers["X-Acting-External-Name"] = @acting_user.name if @acting_user.name.present?
      headers["X-Acting-External-Email"] = @acting_user.email if @acting_user.email.present?

      headers
    end

    def build_upload(source, filename:, content_type:)
      name = File.basename(filename.to_s.tr("\\", "/")).presence || "upload"
      extension = File.extname(name)
      extension = "" unless extension.match?(/\A\.[A-Za-z0-9]{1,8}\z/)

      upload = Tempfile.new(["mitmachbox-upload", extension])
      upload.binmode
      IO.copy_stream(source, upload)
      upload.rewind

      # HTTParty reads these two for the part's filename and Content-Type.
      upload.define_singleton_method(:original_filename) { name }
      upload.define_singleton_method(:content_type) { content_type }

      upload
    end

    def mutating?(verb)
      MUTATING_VERBS.include?(verb)
    end

    # A write needs an acting user unless the client is anonymous (citizen
    # answers). An acting read always needs one, anonymous or not.
    def ensure_acting_user!(verb, path, acting: false)
      return unless acting || mutating?(verb)
      return if @anonymous && !acting
      return if @acting_user.present?

      raise Mitmachbox::Error, "acting_user is required for #{acting ? "acting" : "mutating"} requests (#{verb.to_s.upcase} #{path})"
    end
end
