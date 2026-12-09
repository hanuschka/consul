# Reads the code base and lists everything that can send an email.
#
# spec/mail_matrix_spec.rb compares the result with spec/mail_matrix.yml, the
# overview of all outgoing emails. A new mailer method, a new place that calls
# a mailer or a new scheduled job therefore fails the suite until it has been
# added to the overview.
#
# The scan is text based on purpose: it has to notice code that never runs in a
# spec. It looks at app/, lib/ and config/.
module MailMatrix
  FILE = "spec/mail_matrix.yml".freeze
  # Optional, only on client branches: what a client branch does differently
  # from new-connection. Keeps spec/mail_matrix.yml free of merge conflicts.
  #
  # Everything in the file is added to spec/mail_matrix.yml: new emails, new
  # send sites of an email, new scheduled jobs. A single value (a status, a
  # summary) replaces the one from spec/mail_matrix.yml.
  #
  # The list under "remove" takes out rows the client branch does not have.
  # Every entry is the path to a row; its last step names what goes: a key, a
  # value of a list or the fields that identify a row of a list.
  #
  #   remove:
  #     # an email the branch does not have at all
  #     - [mails, "Mailer#welcome"]
  #     # one send site of an email
  #     - [mails, "Mailer#welcome", sites, { file: app/models/custom/user.rb }]
  #     # a Devise module the branch switched off
  #     - [devise, settings, modules, trackable]
  #
  # Rows are removed first and added second: to change a row, remove it and
  # list the new one. An entry under "remove" that matches nothing fails the
  # suite, so the file cannot go stale.
  CLIENT_FILE = "spec/mail_matrix.client.yml".freeze
  REMOVE_KEY = "remove".freeze

  def self.load
    Matrix.new(read(FILE), read(CLIENT_FILE))
  end

  def self.read(path)
    full_path = Rails.root.join(path)
    return {} unless full_path.exist?

    YAML.safe_load_file(full_path) || {}
  end

  class Scanner
    SOURCE_GLOBS = ["app/**/*.{rb,rake,erb,haml,slim,builder,jbuilder}",
                    "lib/**/*.{rb,rake,erb}",
                    "config/**/*.rb"].freeze
    # Calls between the mailer class and the mail method that do not name the mail.
    CHAIN_CALLS = %w[delay with].freeze
    # Calls that pick the mail method at runtime.
    DYNAMIC_CALLS = %w[public_send send __send__ method].freeze
    PARENS = '(?<parens>\((?:[^()]|\g<parens>)*\))'.freeze
    DELIVERY_CALL = /(?<!["'])\.deliver_(?:now|later)\b|(?<!["'])\.deliver\b(?![_?!])/
    DEVISE_CALL = /\b(send_devise_notification|devise_mailer|send_email_changed_notification|
                      send_password_change_notification|(?:re)?send_\w+_instructions)\b/x
    RAW_TRANSPORT = /ActionMailer::Base\.mail\b|\bMail\.(?:new|deliver)\b|Net::SMTP|\.deliver_(?:now|later)!|
                     \.deliver!/x
    SCHEDULE_ENTRY = /^\s*(rake|runner|command)\s+"([^"]+)"/

    def initialize(root = Rails.root)
      @root = Pathname.new(root)
    end

    # { "Mailer" => ["welcome", ...] } for every mailer class that is used directly.
    def mailers
      @mailers ||= mailer_classes.reject { |klass| klass.descendants.any? }
                                 .to_h { |klass| [klass.name, actions_of(klass)] }
                                 .sort.to_h
    end

    def mails
      mailers.flat_map { |mailer, actions| actions.map { |action| "#{mailer}##{action}" } }.sort
    end

    # [["Mailer#welcome", "app/models/custom/user.rb"], ...]
    def send_sites
      static_calls = scan_calls.reject { |call| call[:dynamic] }

      static_calls.map { |call| ["#{call[:mailer]}##{call[:method]}", call[:file]] }.uniq.sort
    end

    # [["NotificationServiceMailer", "app/services/..."], ...]: the mail method is computed.
    def dynamic_sites
      scan_calls.select { |call| call[:dynamic] }.map { |call| [call[:mailer], call[:file]] }.uniq.sort
    end

    # Files that name a mailer class without calling one of its mails.
    def reference_files
      sending = scan_calls.map { |call| call[:file] }
      naming = sources.select { |_, code| code.match?(reference_pattern) }.keys

      naming.reject { |file| sending.include?(file) || mailer_definition?(file) }.sort
    end

    # Files with a deliver call that is attached neither to a mailer class nor to Devise in the same file.
    def indirect_delivery_files
      known = scan_calls.map { |call| call[:file] } + devise_calls.keys
      sources.select { |_, code| code.match?(DELIVERY_CALL) }.keys.reject { |file| known.include?(file) }.sort
    end

    # { "app/models/user.rb" => ["send_devise_notification", ...] }
    def devise_calls
      sources.filter_map do |file, code|
        calls = code.scan(DEVISE_CALL).flatten.uniq.sort
        [file, calls] if calls.any?
      end.to_h
    end

    def raw_transport_files
      sources.select { |_, code| code.match?(RAW_TRANSPORT) }.keys.sort
    end

    def devise_settings
      {
        "mailer" => Devise.mailer.name,
        "modules" => User.devise_modules.map(&:to_s).sort,
        "reconfirmable" => Devise.reconfirmable,
        "send_email_changed_notification" => Devise.send_email_changed_notification,
        "send_password_change_notification" => Devise.send_password_change_notification
      }
    end

    # ["rake reminders:overdue_deficiency_reports", ...] from config/schedule.rb
    def scheduled_jobs
      strip_comments("config/schedule.rb", @root.join("config/schedule.rb").read)
        .scan(SCHEDULE_ENTRY).map { |kind, job| "#{kind} #{job.sub(/\A-s\s+/, "")}" }.uniq.sort
    end

    # Files that name the given class, e.g. the callers of a notifier service.
    def files_naming(constant, except: nil)
      pattern = /(?<![\w:])(?:::)?#{Regexp.escape(constant)}(?![\w:])/
      sources.select { |file, code| file != except && code.match?(pattern) }.keys.sort
    end

    # The class a file defines by Rails naming, for app/services, app/jobs and lib.
    def unit_for(file)
      match = file.match(%r{\A(?:app/(?:services|jobs)|app/lib|lib)/(.+)\.rb\z})
      return unless match

      constant = match[1].camelize
      constant if constant.safe_constantize
    end

    private

      def actions_of(klass)
        klass.ancestors.take_while { |ancestor| ancestor != ActionMailer::Base }
             .select { |ancestor| ancestor.is_a?(Class) }
             .flat_map { |ancestor| written_actions(ancestor) }
             .map(&:to_s).uniq.sort
      end

      # Only methods written in a mailer file, not accessors Rails generates on the class.
      def written_actions(klass)
        klass.public_instance_methods(false).select do |name|
          klass.instance_method(name).source_location&.first.to_s.include?("/mailers/")
        end
      end

      def sources
        @sources ||= SOURCE_GLOBS.flat_map { |glob| Dir.glob(glob, base: @root) }.uniq.sort.to_h do |file|
          [file, strip_comments(file, @root.join(file).read)]
        end
      end

      def strip_comments(file, code)
        return code.gsub(/<%#.*?%>/m, "") unless file.end_with?(".rb", ".rake")

        code.lines.reject { |line| line.match?(/\A\s*#/) }.join
      end

      # Every mailer class, also the ones that are only a parent (ApplicationMailer, Devise::Mailer).
      def mailer_classes
        @mailer_classes ||= begin
          Rails.application.eager_load!
          ActionMailer::Base.descendants.reject(&:abstract?)
        end
      end

      def mailer_names
        @mailer_names ||= mailer_classes.map(&:name).sort_by { |name| -name.length }
      end

      def names_pattern
        mailer_names.map { |name| Regexp.escape(name) }.join("|")
      end

      def reference_pattern
        @reference_pattern ||= /(?<!\w)(?:#{names_pattern})(?!\w)/
      end

      def call_pattern
        @call_pattern ||= /
          (?<![\w:"'])(?:::)?(?<mailer>#{names_pattern})(?![\w:])
          (?<chain>(?:\s*\.\s*(?:#{CHAIN_CALLS.join("|")})\b\s*#{PARENS}?)*)
          \s*\.\s*(?<method>[a-z_]\w*[?!]?)
        /mx
      end

      def scan_calls
        @scan_calls ||= sources.flat_map do |file, code|
          code.to_enum(:scan, call_pattern).filter_map do
            match = Regexp.last_match
            mailer = match[:mailer]
            method = match[:method]

            if DYNAMIC_CALLS.include?(method)
              { mailer: mailer, file: file, dynamic: true }
            elsif mailers.fetch(mailer, []).include?(method)
              { mailer: mailer, method: method, file: file, dynamic: false }
            end
          end
        end
      end

      def mailer_definition?(file)
        file.start_with?("app/mailers/")
      end
  end

  # spec/mail_matrix.yml, read into the same shapes the scanner returns.
  class Matrix
    # active: sent by a module in use, needs specs.
    # legacy: module no longer offered, listed without specs.
    # unreachable: code that can no longer run, e.g. an action a custom controller replaces.
    STATUSES = %w[active legacy unreachable].freeze
    TIMINGS = %w[immediate delayed scheduled].freeze
    # A caller without a spec of its own says why: one of the statuses that need no spec.
    CALLER_MARKERS = %w[legacy unreachable].freeze

    # unmatched_removals: entries under "remove" in the client file that found nothing to remove.
    attr_reader :data, :unmatched_removals

    def initialize(data, client_data = {})
      @unmatched_removals = []
      @data = deep_merge(without(data, client_data[REMOVE_KEY]), client_data.except(REMOVE_KEY))
    end

    def mails
      data.fetch("mails", {})
    end

    def mail_names
      mails.keys.sort
    end

    # Every entry of every mail, with the mail name added.
    def sites
      mails.flat_map do |mail, entry|
        (entry["sites"] || []).map do |site|
          site.merge("mail" => mail, "status" => site["status"] || entry["status"])
        end
      end
    end

    def send_sites
      listed = sites.reject { |site| site["via"] == "devise" }
                    .filter_map { |site| [site["mail"], site["file"]] if site["file"] }

      (listed + bulk_site_mails).uniq.sort
    end

    # Files that send many mails for one and the same reason, e.g. a rake task for testing.
    def bulk_sites
      data.fetch("bulk_sites", {})
    end

    def bulk_site_mails
      bulk_sites.flat_map { |file, entry| entry.fetch("mails").map { |mail| [mail, file] } }
    end

    def dynamic_sites
      data.fetch("dynamic_sites", {}).map { |file, entry| [entry["mailer"], file] }.sort
    end

    # Mails a dynamic call can reach have to be listed as sites of that file too.
    def dynamic_site_mails
      data.fetch("dynamic_sites", {}).flat_map do |file, entry|
        entry.fetch("actions").map { |action| ["#{entry["mailer"]}##{action}", file] }
      end.sort
    end

    def reference_files
      data.fetch("references", {}).keys.sort
    end

    def indirect_delivery_files
      data.fetch("indirect_delivery_calls", {}).keys.sort
    end

    def devise_calls
      data.dig("devise", "call_sites").to_h.transform_values { |entry| entry.fetch("calls").sort }
    end

    def devise_settings
      data.dig("devise", "settings").to_h
    end

    def raw_transport_files
      data.fetch("raw_transports", {}).keys.sort
    end

    def scheduled_jobs
      data.fetch("scheduled_jobs", {}).keys.sort
    end

    def scheduled_jobs_sending_email
      data.fetch("scheduled_jobs", {}).select { |_, entry| entry["sends_email"] }.keys.sort
    end

    private

      # The overview without the rows a client branch does not have.
      def without(data, paths)
        Array.wrap(paths).each_with_object(data.deep_dup) do |path, kept|
          *steps, target = Array.wrap(path)
          container = steps.reduce(kept) { |node, step| node[step] if node.is_a?(Hash) }

          unmatched_removals << path unless remove_from(container, target)
        end
      end

      def remove_from(container, target)
        case container
        when Hash
          container.key?(target).tap { container.delete(target) }
        when Array
          rows = container.select { |row| same_row?(row, target) }

          rows.any?.tap { container.reject! { |row| rows.include?(row) } }
        else
          false
        end
      end

      # A row of a list is named by some of its fields, e.g. the file of a send site.
      def same_row?(row, target)
        return row == target unless row.is_a?(Hash) && target.is_a?(Hash)

        target.any? && target.all? { |key, value| row[key] == value }
      end

      def deep_merge(base, extra)
        base.merge(extra) do |_, old, new|
          if old.is_a?(Hash) && new.is_a?(Hash)
            deep_merge(old, new)
          elsif old.is_a?(Array) && new.is_a?(Array)
            old + new
          else
            new
          end
        end
      end
  end
end
