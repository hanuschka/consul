# Builds the sample content of the demo instance from db/demo_instance/content.yml:
# one projekt per phase type, the projekt with every phase type, Mängelmelder, Angebote,
# Vorhabenliste, the Mitmachboxen page and the top navigation.
#
# Idempotent: records are found by name or title and updated, never created twice. Every
# run moves the dates along (phases running, events upcoming), so the nightly reset calls it
# again after removing what visitors added. Records that existed before the first run are
# left alone, except the all-phases projekt (missing phase types are added, phases that are
# about to end are extended) and the older projekts listed under hidden_projekts.
class DemoInstance::Seeder
  PHASE_START = -21
  PHASE_END = 90
  EXTEND_IF_ENDING_WITHIN = 30
  CITIZEN_EMAIL = "demo-buerger-%<index>d@example.com".freeze
  STAFF_EMAIL = "demo-verwaltung@example.com".freeze

  MODULE_SETTINGS = %w[
    process.deficiency_reports
    process.offers
    process.municipal_plans
    extended_feature.general.enable_projekt_events_page
  ].freeze

  attr_reader :today, :content, :log, :force

  def self.call(...)
    new(...).call
  end

  def initialize(today: Date.current, force: false,
                 log: ->(message) { Rails.logger.info("[DemoInstance] #{message}") })
    @today = today
    @force = force
    @log = log
    @content = DemoInstance.content
  end

  def call
    DemoInstance.ensure_instance!(force: force)

    I18n.with_locale(:de) do
      enable_modules
      single_projekts = content["projekts"].map { |data| seed_single_projekt(data) }
      all_phases = seed_all_phases_projekt
      hide_older_projekts
      seed_deficiency_reports
      seed_offers
      seed_municipal_plans
      page = seed_mitmachboxen_page([single_projekts.last, all_phases])
      seed_navigation(all_phases, single_projekts, page)

      { projekts: single_projekts + [all_phases], page: page }
    end
  end

  def citizens
    @citizens ||= content["citizens"].each_with_index.map do |data, index|
      demo_user(format(CITIZEN_EMAIL, index: index + 1), data["username"],
                gender: data["gender"], date_of_birth: data["age"].years.ago.to_date)
    end
  end

  def staff
    @staff ||= demo_user(STAFF_EMAIL, content.dig("staff", "username"))
  end

  private

    def date(offset)
      today + offset.days
    end

    def citizen(index)
      citizens[index % citizens.size]
    end

    # ---- settings -------------------------------------------------------------------

    def enable_modules
      MODULE_SETTINGS.each { |key| Setting[key] = "active" unless Setting[key].present? }
      Current.settings = nil
    end

    # ---- users ----------------------------------------------------------------------

    # Fictitious accounts on example.com, with every mail notification switched off.
    def demo_user(email, username, gender: nil, date_of_birth: nil)
      user = User.find_or_initialize_by(email: email)

      if user.new_record?
        password = "#{SecureRandom.base58(20)}aA1!"
        user.password = password
        user.password_confirmation = password
      end

      user.assign_attributes(
        username: username, gender: gender, date_of_birth: date_of_birth,
        terms_data_storage: "1", terms_data_protection: "1", terms_general: "1",
        confirmed_at: user.confirmed_at || Time.current, verified_at: user.verified_at || Time.current,
        public_activity: true, newsletter: false, email_digest: false, email_on_comment: false,
        email_on_comment_reply: false, email_on_direct_message: false, email_on_proposal_notification: false
      )
      user.save!
      user
    end

    # ---- projekts -------------------------------------------------------------------

    def seed_single_projekt(data)
      projekt = find_or_create_projekt(data)
      phase = projekt.projekt_phases.find_by(type: phase_class(data["type"]).name) ||
              phase_class(data["type"]).create!(projekt: projekt, given_order: 1, phase_tab_name: data["tab"],
                                                 active: true, frontend_visibility: true).reload
      phase.update!(active: true, frontend_visibility: true, phase_tab_name: data["tab"],
                    start_date: date(PHASE_START), end_date: date(PHASE_END))
      seed_phase_content(phase, data)
      log.call("Projekt #{projekt.id} #{projekt.name}: #{data["type"]} #{phase.id}")
      projekt
    end

    def seed_all_phases_projekt
      data = content["all_phases_projekt"]
      projekt = Projekt.find_by(name: data["name"])
      existed = projekt.present?
      projekt ||= find_or_create_projekt(data)
      projekt.update!(activated: true, show_in_overview_page: true)
      attach_image(projekt, data["image"])
      add_missing_phases(projekt)
      keep_running(projekt)
      log.call("All-phases projekt #{projekt.id} #{projekt.name} (#{existed ? "adopted" : "created"}): " \
               "#{projekt.projekt_phases.count} phases")
      projekt
    end

    def add_missing_phases(projekt)
      present_types = projekt.projekt_phases.pluck(:type)
      order = projekt.projekt_phases.maximum(:given_order).to_i

      content["projekts"].each do |data|
        klass = phase_class(data["type"])
        next if present_types.include?(klass.name)

        order += 1
        phase = klass.create!(projekt: projekt, given_order: order, phase_tab_name: data["tab"],
                              active: true, frontend_visibility: true,
                              start_date: date(PHASE_START), end_date: date(PHASE_END)).reload
        seed_phase_content(phase, data)
      end
    end

    # The all-phases projekt keeps its own dates; only what is about to end is extended,
    # so every phase stays open. Event phases end with their last event, so they get the
    # demo events again, with dates ahead.
    def keep_running(projekt)
      limit = date(EXTEND_IF_ENDING_WITHIN)
      projekt.update!(total_duration_end: date(PHASE_END + 30)) if projekt.total_duration_end&.<(limit)

      projekt.projekt_phases.each do |phase|
        phase.update!(active: true) unless phase.active?
        if phase.is_a?(ProjektPhase::EventPhase)
          ending = phase.end_date.present? && phase.end_date < limit
          seed_event_content(phase, projekt_data("event")) if ending
          next
        end

        if phase.is_a?(ProjektPhase::BudgetPhase)
          keep_budget_running(phase.budget) if phase.end_date.nil? || phase.end_date < limit
        elsif phase.end_date.present? && phase.end_date < limit
          phase.update!(end_date: date(PHASE_END))
        end

        next unless phase.is_a?(ProjektPhase::VotingPhase)

        phase.polls.each do |poll|
          poll.update!(ends_at: date(PHASE_END).end_of_day) if poll.ends_at.present? && poll.ends_at < limit
        end
      end
    end

    def projekt_data(key)
      content["projekts"].find { |data| data["key"] == key }
    end

    def find_or_create_projekt(data)
      projekt = Projekt.find_by(name: data["name"]) ||
                Projekt.create!(name: data["name"], total_duration_start: date(PHASE_START - 9),
                                total_duration_end: date(PHASE_END + 30))
      projekt.update!(activated: true, show_in_overview_page: true,
                      total_duration_start: date(PHASE_START - 9), total_duration_end: date(PHASE_END + 30))
      projekt.page.update!(subtitle: data["subtitle"], status: "published")
      seed_projekt_body(projekt, data["body"])
      attach_image(projekt, data["image"])
      projekt
    end

    def seed_projekt_body(projekt, body)
      block = projekt.content_blocks.find_or_initialize_by(key: "demo_instance_#{projekt.id}_intro")
      block.assign_attributes(name: "custom", locale: "de", position: 0)
      block.body = body
      block.save!
    end

    def attach_image(projekt, filename)
      return if filename.blank? || projekt.page.image.present?

      path = DemoInstance::CONTENT_DIR.join("images", filename)
      return unless path.exist?

      result = Projekts::AttachPageImageService.call(projekt: projekt, user: staff, data: path.binread,
                                                     filename: filename, content_type: "image/jpeg")
      log.call("Image #{filename} not attached: #{result.error}") unless result.success?
    end

    def hide_older_projekts
      Projekt.where(name: content["hidden_projekts"]).find_each do |projekt|
        projekt.update!(show_in_overview_page: false, show_in_navigation: false)
      end
    end

    def phase_class(type)
      "ProjektPhase::#{type}".constantize.tap do |klass|
        raise ArgumentError,
"Unknown phase type #{type}" unless ProjektPhase::PROJEKT_PHASES_TYPES.include?(klass.name)
      end
    end

    # ---- phase content --------------------------------------------------------------

    def seed_phase_content(phase, data)
      method = "seed_#{data["key"]}_content"
      send(method, phase, data)
    end

    def seed_comment_content(phase, data)
      data["comments"].each_with_index do |body, index|
        Comment.find_or_create_by!(commentable: phase, user: citizen(index), body: body)
      end
    end

    def seed_proposal_content(phase, data)
      data["proposals"].each_with_index do |item, index|
        proposal = find_translated(phase.resources, :title, item["title"]) ||
                   phase.resources.new(title: item["title"])
        proposal.assign_attributes(projekt_phase: phase, author: citizen(index),
                                   description: item["description"],
                                   responsible_name: citizen(index).username, resource_terms: "1",
                                   draft: false, published_at: proposal.published_at || Time.current,
                                   admin_accepted: true)
        proposal.save!(validate: false)

        citizens.first(item["votes"]).each do |voter|
          proposal.vote_by(voter: voter, vote: "yes") unless proposal.votes_for.exists?(voter: voter)
        end

        comment = data["comments"][index]
        Comment.find_or_create_by!(commentable: proposal, user: citizen(index + 4), body: comment) if comment
      end
    end

    def seed_point_of_interest_content(phase, data)
      categories = data["categories"].each_with_index.map do |item, index|
        category = phase.projekt_point_of_interest_categories.find_or_initialize_by(name: item["name"])
        category.update!(color: item["color"], icon: item["icon"], position: index)
        category
      end

      data["pins"].each_with_index do |item, index|
        pin = find_translated(phase.projekt_point_of_interest_pins, :title, item["title"]) ||
              phase.projekt_point_of_interest_pins.new(title: item["title"])
        pin.assign_attributes(description: item["description"], author: citizen(index),
                              projekt_point_of_interest_category: categories[item["category"]])
        pin.save!
        place_pin(pin, item["offset"])
      end
    end

    def seed_question_content(phase, data)
      data["questions"].each do |item|
        question = find_translated(phase.questions, :title, item["title"]) ||
                   phase.questions.create!(title: item["title"], author: staff)
        item["options"].each do |value|
          next if find_translated(question.question_options, :value, value)

          question.question_options.create!(value: value)
        end
      end
    end

    def seed_voting_content(phase, data)
      poll = phase.polls.order(:id).first
      poll.update!(starts_at: date(PHASE_START).beginning_of_day, ends_at: date(PHASE_END).end_of_day,
                   published: true, live: true, results_enabled: true, stats_enabled: true)

      data["poll"].each do |item|
        question = find_translated(poll.questions, :title, item["title"])
        unless question
          question = Poll::Question.new(poll: poll, author: staff, title: item["title"])
          question.votation_type = VotationType.new(vote_type: "unique")
          question.save!
          item["options"].each_with_index do |title, index|
            Poll::Question::Answer.create!(question: question, title: title, given_order: index + 1)
          end
        end

        weighted = item["votes"].each_with_index.flat_map { |weight, index| Array.new(weight, index) }
        citizens.each_with_index do |voter, index|
          next if Poll::Answer.exists?(question_id: question.id, author_id: voter.id)

          answer = item["options"][weighted[(index * 7) % weighted.size]]
          Poll::Answer.create!(question_id: question.id, author: voter, answer: answer, answer_weight: 1)
          Poll::Voter.find_or_create_by!(user: voter, poll: poll, origin: "web")
        end
      end
    end

    def seed_iframe_content(phase, data)
      lat, lng = map_centre
      url = format(data["iframe_url"], west: (lng - 0.03).round(4), south: (lat - 0.02).round(4),
                                        east: (lng + 0.03).round(4), north: (lat + 0.02).round(4))
      phase_setting(phase, "option.general.iframe_url", url)
    end

    def seed_budget_content(phase, data)
      budget = phase.budget
      keep_budget_running(budget)
      heading = budget.heading
      heading.update!(price: 20_000) if heading.price.to_i < 20_000

      data["investments"].each_with_index do |item, index|
        investment = find_translated(budget.investments, :title, item["title"]) ||
                     budget.investments.new(title: item["title"])
        investment.assign_attributes(heading: heading, group: heading.group, budget: budget,
                                     author: citizen(index),
                                     description: item["description"], price: item["price"],
                                     resource_terms: "1", feasibility: "undecided")
        investment.save!(validate: false)
      end
    end

    # Accepting proposals runs from three weeks ago for three months, the stages before it end
    # when it starts and the later ones follow it. Written as one chain without validation,
    # because each stage checks its dates against the neighbours that are still to be moved.
    def keep_budget_running(budget)
      return if budget.blank?

      stages = budget.phases.sort_by { |stage| Budget::Phase::PHASE_KINDS.index(stage.kind) }
      accepting = stages.index { |stage| stage.kind == "accepting" }
      accepting_start = date(PHASE_START).beginning_of_day

      stages.each_with_index do |stage, index|
        starts = accepting_start + ((index - accepting) * 30).days
        starts = date(PHASE_END).beginning_of_day + ((index - accepting - 1) * 30).days if index > accepting
        ends = index == accepting ? date(PHASE_END).beginning_of_day : starts + 30.days
        stage.update_columns(enabled: stage.kind != "drafting", starts_at: starts, ends_at: ends)
      end
      budget.update!(phase: "accepting", published: true)
    end

    def seed_legislation_content(phase, data)
      process = phase.legislation_process
      draft = process.draft_versions.find_by(title: data.dig("draft", "title")) ||
              process.draft_versions.new(title: data.dig("draft", "title"))
      draft.assign_attributes(body: data.dig("draft", "body"), status: "published", final_version: false)
      draft.save!
    end

    def seed_formular_content(phase, data)
      formular = phase.formular
      phase_setting(phase, "option.general.primary_formular_cutoff_date", "")

      data["fields"].each_with_index do |item, index|
        field = find_translated(formular.formular_fields, :name, item["name"]) ||
                formular.formular_fields.new(name: item["name"])
        field.assign_attributes(kind: item["kind"], required: item["required"], given_order: index + 1)
        field.drop_down_options = item["drop_down_options"] if item["drop_down_options"]
        field.save!
      end
    end

    def seed_event_content(phase, data)
      data["events"].each do |item|
        event = find_translated(phase.projekt_events, :title, item["title"]) ||
                phase.projekt_events.new(title: item["title"])
        starts = date(item["days"]).in_time_zone.change(hour: item["hour"])
        event.assign_attributes(description: item["description"], location: item["location"],
                                datetime: starts, end_datetime: starts + 2.hours)
        event.save!
      end
    end

    def seed_milestone_content(phase, data)
      data["milestones"].each do |item|
        milestone = find_translated(phase.milestones, :title, item["title"]) ||
                    phase.milestones.new(title: item["title"])
        milestone.assign_attributes(description: item["description"], publication_date: date(item["days"]))
        milestone.save!
      end
    end

    def seed_projekt_notification_content(phase, data)
      data["notifications"].each do |item|
        notification = phase.projekt_notifications.find_or_initialize_by(title: item["title"])
        notification.update!(body: item["body"])
      end
    end

    def seed_livestream_content(phase, data)
      item = data["livestream"]
      livestream = phase.projekt_livestreams.find_or_initialize_by(url: item["url"])
      livestream.update!(title: item["title"], description: item["description"],
                         starts_at: date(item["days"]).in_time_zone.change(hour: 19))
    end

    def seed_argument_content(phase, data)
      data["arguments"].each do |item|
        argument = phase.projekt_arguments.find_or_initialize_by(name: item["name"])
        argument.update!(position: item["position"], pro: item["pro"], note: item["note"])
      end
    end

    # A feed needs an account at rss.app; without one the phase shows its empty card.
    def seed_newsfeed_content(_phase, _data); end

    # The survey lives on the Mitmachbox platform: copied once from the survey of the
    # older Mitmachbox projekt, questions included.
    def seed_mitmachbox_content(phase, data)
      return if phase.mitmachbox_survey_id.present? || !Mitmachbox.configured?

      source = Projekt.find_by(name: data["survey_source_projekt"])&.projekt_phases
                      &.find_by(type: "ProjektPhase::MitmachboxPhase")
      return if source&.mitmachbox_survey_id.blank?

      Mitmachbox::CopyRemoteSurveyService.call(source_phase: source, copy_phase: phase, acting_user: staff)
    rescue Mitmachbox::Error => e
      log.call("Mitmachbox survey not copied for phase #{phase.id}: #{e.message}")
    end

    # ---- modules --------------------------------------------------------------------

    def seed_deficiency_reports
      data = content["deficiency_reports"]
      DeficiencyReport::Status.create_default_objects
      statuses = DeficiencyReport::Status.order(:given_order).to_a

      categories = data["categories"].each_with_index.map do |item, index|
        category = find_translated(DeficiencyReport::Category.all, :name, item["name"]) ||
                   DeficiencyReport::Category.new(name: item["name"])
        category.update!(color: item["color"], icon: item["icon"],
                         given_order: category.given_order || (100 + index))
        category
      end

      data["reports"].each_with_index do |item, index|
        report = find_translated(DeficiencyReport.all, :title, item["title"]) ||
                 DeficiencyReport.new(title: item["title"], resource_terms: "1")
        status = statuses[item["status"]] || statuses.first
        report.assign_attributes(description: item["description"], author: citizen(index),
                                 category: categories[item["category"]], official_answer: item["answer"])
        report.status_changed_at = Time.current if report.status != status
        report.status = status
        report.map_location ||= MapLocation.new(map_location_attributes(item["offset"]))
        report.save!
      end
    end

    def seed_offers
      data = content["offers"]
      categories = data["categories"].to_h do |kind, names|
        [kind, names.map do |name|
          find_translated(Offer::Category.where(kind: kind), :name, name) ||
            Offer::Category.create!(kind: kind, name: name)
        end]
      end
      providers = data["providers"].map { |name| Offer::Provider.find_or_create_by!(name: name) }

      data["items"].each do |item|
        offer = find_translated(Offer.all, :title, item["title"]) || Offer.new(title: item["title"])
        offer.assign_attributes(short_description: "<p>#{item["description"]}</p>",
                                address: item["address"], provider: providers[item["provider"]],
                                author: staff, location_type: "on_site",
                                deactivated_at: nil, suspended_at: nil, expires_on: nil)
        wanted = [categories["offer_type"][item["offer_type"]],
                  categories["social_area"][item["social_area"]]]
        wanted.each do |category|
          offer.category_assignments.build(category: category) unless offer.category_assignments.any? do |a|
 a.category == category end
        end
        offer.map_location ||= MapLocation.new(map_location_attributes(item["offset"]))
        offer.save!
      end
    end

    def seed_municipal_plans
      data = content["municipal_plans"]
      topics = data["topics"].map do |name|
        find_translated(MunicipalPlan::Topic.all, :name, name) || MunicipalPlan::Topic.create!(name: name)
      end
      officer = MunicipalPlan::Officer.find_or_create_by!(user: staff)
      district = RegisteredAddress::District.order(:id).first ||
                 RegisteredAddress::District.create!(name: "Innenstadt")

      data["plans"].each do |item|
        plan = find_translated(MunicipalPlan.all, :title, item["title"]) ||
               MunicipalPlan.new(title: item["title"])
        plan.assign_attributes(short_description: item["short_description"],
                               processing_status: item["processing_status"],
                               next_steps: item["next_steps"], responsible: officer,
                               city_wide: item["city_wide"].present?, status: "published")
        topic = topics[item["topic"]]
        plan.topic_assignments.build(topic: topic) unless plan.topic_assignments.any? { |a| a.topic == topic }

        unless plan.city_wide?
          plan.district_assignments.build(district: district) if plan.district_assignments.none?
          plan.map_location ||= MapLocation.new(map_location_attributes(item["offset"]))
        end
        plan.save!
      end
    end

    # ---- Mitmachboxen page and navigation ---------------------------------------------

    # A projekt page without phases: unlike a landing page it keeps the top navigation.
    # Hidden from the projekt overview, reached through its own navigation entry.
    def seed_mitmachboxen_page(projekts)
      data = content["mitmachboxen_page"]
      body = DemoInstance::MitmachboxenPage.html(projekts.compact)
      page = find_or_create_projekt(data.merge("body" => body))
      page.update!(show_in_overview_page: false)
      page
    end

    # The global top navigation belongs to the demo build: entries it does not know are removed.
    def seed_navigation(all_phases, single_projekts, page)
      presets = %w[projekts deficiency_reports events offers municipal_plans]
      top_level = presets.map { |preset| { kind: "presets", preset: preset } } +
                  [{ kind: "projekts", projekt_id: page.id }]
      titles = content.fetch("navigation_titles", {})
      items = top_level.each_with_index.map do |attributes, index|
        navbar_item(attributes, index + 1, titles[attributes[:preset] || "mitmachboxen"])
      end

      children = [[all_phases, content.dig("all_phases_projekt", "nav_title")]] +
                 single_projekts.zip(content["projekts"].pluck("nav_title")).sort_by(&:last)
      items += children.each_with_index.map do |(projekt, title), index|
        navbar_item({ kind: "projekts", projekt_id: projekt.id, parent_id: items.first.id }, index + 1, title)
      end

      NavbarItem.global.where.not(id: items.map(&:id)).order(parent_id: :desc).each(&:destroy!)
    end

    def navbar_item(attributes, position, custom_title = nil)
      item = NavbarItem.global.find_or_initialize_by({ parent_id: nil }.merge(attributes))
      item.update!(position: position, custom_title: custom_title, open_in_new_tab: false)
      item
    end

    # ---- helpers --------------------------------------------------------------------

    def phase_setting(phase, key, value)
      phase.settings.find_or_initialize_by(key: key).update!(value: value)
    end

    def find_translated(scope, attribute, value)
      table = scope.klass.translation_class.table_name
      scope.joins(:translations).find_by(table => { attribute => value, locale: "de" })
    end

    def map_centre
      [Setting["map.latitude"].to_f, Setting["map.longitude"].to_f]
    end

    def map_location_attributes(offset)
      lat, lng = map_centre
      lat += offset[0]
      lng += offset[1]
      { latitude: lat, longitude: lng, zoom: Setting["map.zoom"].presence || 14,
        features: MapLocation.point_feature_collection(latitude: lat, longitude: lng) }
    end

    # Saving a map location looks up its address, so an unchanged pin is left as it is.
    def place_pin(record, offset)
      lat, lng = map_centre
      lat += offset[0]
      lng += offset[1]
      pin = record.map_location
      wanted = [lat.round(6), lng.round(6)]
      return if pin && [pin.latitude, pin.longitude].map { |value| value.to_f.round(6) } == wanted

      MapLocation.create_pin!(mappable: record, latitude: lat, longitude: lng)
    end
end
