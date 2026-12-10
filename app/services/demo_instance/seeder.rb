# Builds the sample content of the demo instance from db/demo_instance/content.yml:
# one projekt per phase type, the projekt with every phase type, Mängelmelder, Angebote,
# Vorhabenliste, Ideenplattform, the Mitmachboxen page and the top navigation.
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
  AI_SYSTEM = "OpenAI".freeze
  AI_MODEL = "gpt-image-2".freeze

  MODULE_SETTINGS = %w[
    process.deficiency_reports
    process.ideas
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
      centre_map
      seeded = content["projekts"].map { |data| seed_single_projekt(data) }
      single_projekts = seeded.map(&:first)
      all_phases = seed_all_phases_projekt
      centre_projekt_maps(single_projekts + [all_phases])
      hide_older_projekts
      seed_deficiency_reports
      seed_offers
      seed_municipal_plans
      seed_ideas
      draw_card_images
      links = projekt_links(single_projekts, all_phases)
      seed_page_blocks(seeded, all_phases, links)
      page = seed_mitmachboxen_page([single_projekts.last, all_phases], links)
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

    # Every map of the demo shows the same city, close enough that each pin stands on its own.
    # The overview maps (Mängelmelder and the like) read the default map location instead.
    def centre_map
      content["map"].each { |key, value| Setting["map.#{key}"] = value.to_s }
      Current.settings = nil
      MapLocation.default.update_columns(content["map"].symbolize_keys)
    end

    # Projekts and phases keep a map of their own, copied from the settings when they were
    # created. Written without callbacks, because saving a map location looks up its address.
    def centre_projekt_maps(projekts)
      lat, lng = map_centre
      projekts.each do |projekt|
        [projekt.map_location, *projekt.projekt_phases.map(&:map_location)].compact.each do |location|
          location.update_columns(latitude: lat, longitude: lng, zoom: content.dig("map", "zoom"))
        end
      end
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
      phase = seed_phase(projekt, data)
      seed_phase_content(phase, data)
      log.call("Projekt #{projekt.id} #{projekt.name}: #{data["type"]} #{phase.id}")
      [projekt, phase]
    end

    # The one phase of a projekt page, running around today.
    def seed_phase(projekt, data)
      phase = projekt.projekt_phases.find_by(type: phase_class(data["type"]).name) ||
              phase_class(data["type"]).create!(projekt: projekt, given_order: 1, phase_tab_name: data["tab"],
                                                 active: true, frontend_visibility: true).reload
      phase.update!(active: true, frontend_visibility: true, phase_tab_name: data["tab"],
                    start_date: date(PHASE_START), end_date: date(PHASE_END))
      phase
    end

    # Pages of the demo projekts by key, for blocks that link from one page to another.
    def projekt_links(single_projekts, all_phases)
      links = content["projekts"].pluck("key").zip(single_projekts.map(&:url)).to_h
      links.merge(content.dig("all_phases_projekt", "key") => all_phases.url)
    end

    # Written after every projekt exists, so a block can link to any of them.
    def seed_page_blocks(seeded, all_phases, links)
      content["projekts"].zip(seeded).each do |data, (projekt, phase)|
        DemoInstance::PageBlocks.call(projekt: projekt, key: data["key"], phase: phase,
                                      fallback_body: data["body"], user: staff, links: links)
      end
      seed_all_phases_blocks(all_phases, links)
    end

    def seed_all_phases_projekt
      data = content["all_phases_projekt"]
      projekt = Projekt.find_by(name: data["name"])
      existed = projekt.present?
      projekt ||= find_or_create_projekt(data)
      projekt.update!(activated: true, show_in_overview_page: true)
      attach_image(projekt, data["image"])
      add_missing_phases(projekt)
      order_phases(projekt)
      keep_running(projekt)
      seed_mitmachbox_content(projekt.projekt_phases.find_by(type: "ProjektPhase::MitmachboxPhase"), data)
      @all_phases_existed = existed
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

    # The phase tabs follow the module order of content.yml; phases of other types come last.
    def order_phases(projekt)
      types = content["projekts"].map { |data| phase_class(data["type"]).name }
      phases = projekt.projekt_phases.sort_by do |phase|
        [types.index(phase.type) || types.size, phase.given_order.to_i]
      end
      phases.each_with_index { |phase, index| phase.update_column(:given_order, index + 1) }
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
      attach_image(projekt, data["image"])
      projekt
    end

    # The adopted projekt keeps its own page blocks; only empty sidebar and phase
    # introductions are filled, each phase with the text written for its type.
    def seed_all_phases_blocks(projekt, links)
      data = content["all_phases_projekt"]
      blocks = DemoInstance::PageBlocks.new(projekt: projekt, key: data["key"], user: staff, links: links,
                                            fallback_body: @all_phases_existed ? nil : data["body"])
      blocks.call

      content["projekts"].each do |phase_data|
        phase = projekt.projekt_phases.find_by(type: phase_class(phase_data["type"]).name)
        next unless phase

        file = DemoInstance::CONTENT_DIR.join("blocks", data["key"], "phases", "#{phase_data["key"]}.html")
        blocks.write_guarded("projekt_footer_tab_explainer_#{phase.id}", file)
      end
    end

    # Generated pictures are attached marked as AI output (label on the banner, marker in the
    # file). A generated picture attached unmarked by an earlier run is attached again, marked.
    def attach_image(projekt, filename)
      return if filename.blank?

      generated = content.fetch("ai_generated_images", []).include?(filename)
      image = projekt.page.image
      return if image.present? && (!generated || image.ai_generated?)

      path = DemoInstance::CONTENT_DIR.join("images", filename)
      return unless path.exist?

      result = Projekts::AttachPageImageService.call(
        projekt: projekt, user: staff, data: path.binread, filename: filename, content_type: "image/jpeg",
        ai_generated: generated, ai_system: AI_SYSTEM, ai_system_version: AI_MODEL
      )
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
      labels = seed_labels(phase, data["labels"])

      data["proposals"].each_with_index do |item, index|
        proposal = find_translated(phase.resources, :title, item["title"]) ||
                   phase.resources.new(title: item["title"])
        proposal.assign_attributes(projekt_phase: phase, author: citizen(index),
                                   description: item["description"],
                                   responsible_name: citizen(index).username, resource_terms: "1",
                                   draft: false, published_at: proposal.published_at || Time.current,
                                   admin_accepted: true)
        proposal.save!(validate: false)
        dress_resource(proposal, item, labels)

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
        attach_resource_image(pin, item["image"])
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
      phase.update!(description: "<p>#{data["phase_description"]}</p>") if data["phase_description"]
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
      labels = seed_labels(phase, data["labels"])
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
        dress_resource(investment, item, labels)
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
                                datetime: starts, end_datetime: starts + 2.hours,
                                registration_enabled: item["registration"] || item["max_attendees"].present?,
                                max_attendees: item["max_attendees"], admin_emails: nil,
                                **accessibility(item))
        event.save!
        attach_resource_image(event, item["image"])
      end
    end

    # Registration without a limit, with a limit and none at all, and the accessibility offers
    # an event names: each flag the content does not list is switched off.
    def accessibility(item)
      offered = item.fetch("accessibility", [])
      flags = Projekts::ProjektEvents::AccessibilityComponent::FLAGS.keys
      flags.index_with { |flag| offered.include?(flag.to_s) }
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

    # The survey lives on the Mitmachbox platform: copied once from the survey of the older
    # Mitmachbox projekt, or, when that one is gone, created with the questions of content.yml.
    def seed_mitmachbox_content(phase, data)
      return if phase.blank? || phase.mitmachbox_survey_id.present? || !Mitmachbox.configured?

      copy_mitmachbox_survey(phase, data) || create_mitmachbox_survey(phase, data["survey_questions"])
    rescue Mitmachbox::Error => e
      log.call("Mitmachbox survey not set up for phase #{phase.id}: #{e.message}")
    end

    def copy_mitmachbox_survey(phase, data)
      source = Projekt.find_by(name: data["survey_source_projekt"])&.projekt_phases
                      &.find_by(type: "ProjektPhase::MitmachboxPhase")
      return false if source&.mitmachbox_survey_id.blank?

      Mitmachbox::CopyRemoteSurveyService.call(source_phase: source, copy_phase: phase, acting_user: staff)
    rescue Mitmachbox::Error => e
      log.call("Mitmachbox survey not copied for phase #{phase.id}: #{e.message}")
      false
    end

    def create_mitmachbox_survey(phase, questions)
      return if questions.blank?

      survey_id = Mitmachbox::CreateRemoteSurveyService.call(projekt_phase: phase, acting_user: staff)["id"]
      client = Mitmachbox::Client.new(acting_user: staff)
      version_id = client.surveys.find(survey_id)["draft_version"]["id"]

      questions.each do |item|
        question = client.questions.create(survey_id, version_id, prompt: item["title"],
                                           question_type: "single_choice", required: true)
        item["options"].each do |label|
          client.options.create(survey_id, version_id, question["id"], label: label)
        end
      end
      client.versions.publish(survey_id, version_id)
      log.call("Mitmachbox survey #{survey_id} created for phase #{phase.id}")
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
        place_pin(report, item["offset"])
        attach_resource_image(report, item["image"])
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
        place_pin(offer, item["offset"])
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
        place_pin(plan, item["offset"]) unless plan.city_wide?
      end
    end

    # The acceptance date moves with the day, so the running ideas keep running and the
    # archived one stays archived. Written without callbacks: it is audited on every change.
    def seed_ideas
      data = content["ideas"]
      categories = data["categories"].each_with_index.map do |item, index|
        category = find_translated(Idea::Category.unscoped, :name, item["name"]) ||
                   Idea::Category.new(name: item["name"])
        category.update!(color: item["color"], icon: item["icon"],
                         given_order: category.given_order || (100 + index))
        category
      end

      data["items"].each_with_index do |item, index|
        idea = find_translated(Idea.all, :title, item["title"]) ||
               Idea.new(title: item["title"], resource_terms: "1")
        idea.assign_attributes(description: "<p>#{item["description"]}</p>", author: citizen(index),
                               category: categories[item["category"]], official_answer: item["answer"],
                               timeframe: item["timeframe"], votes_needed_for_success: item["needed"])
        idea.admin_accepted_at ||= date(item["accepted"])
        idea.save!
        idea.update_columns(admin_accepted_at: date(item["accepted"]).beginning_of_day)
        place_pin(idea, item["offset"])
        attach_resource_image(idea, item["image"])
        support(idea, item["votes"])
      end
    end

    def support(idea, count)
      citizens.first(count).each { |voter| idea.vote_by(voter: voter, vote: "yes") }
    end

    # ---- Mitmachboxen page and navigation ---------------------------------------------

    # A projekt page: unlike a landing page it keeps the top navigation. Hidden from the projekt
    # overview, reached through its own navigation entry. Its one phase is a Mitmachbox to try
    # out below the text: the survey is answered on the page, so a visitor needs no box.
    def seed_mitmachboxen_page(projekts, links)
      data = content["mitmachboxen_page"]
      body = DemoInstance::MitmachboxenPage.html(projekts.compact)
      page = find_or_create_projekt(data)
      page.update!(show_in_overview_page: false)
      phase = seed_phase(page, data)
      phase_setting(phase, "feature.general.answer_survey_online", "active")
      seed_mitmachbox_content(phase, data)
      DemoInstance::PageBlocks.call(projekt: page, key: data["key"], phase: phase, fallback_body: body,
                                    user: staff, links: links)
      page
    end

    # The global top navigation belongs to the demo build: entries it does not know are removed.
    def seed_navigation(all_phases, single_projekts, page)
      titles = content.fetch("navigation_titles", {})
      presets = %w[projekts deficiency_reports events offers municipal_plans ideas]
      top_level = presets.map { |preset| [{ kind: "presets", preset: preset }, titles[preset]] } +
                  [[{ kind: "projekts", projekt_id: page.id }, titles["mitmachboxen"]]]
      landing_page_entry = navigation_landing_page_entry
      top_level.insert(1, landing_page_entry) if landing_page_entry
      items = top_level.each_with_index.map do |(attributes, title), index|
        navbar_item(attributes, index + 1, title)
      end

      # Each entry reads "Projekt name (module)": the projekt with every phase type first, then the
      # modules in the order of content.yml, the order of app.demokratie.today.
      listed = content["projekts"].zip(single_projekts).reject { |data, _| data["in_menu"] == false }
      children = [[all_phases, nav_title(content["all_phases_projekt"])]] +
                 listed.map { |data, projekt| [projekt, nav_title(data)] }
      items += children.each_with_index.map do |(projekt, title), index|
        navbar_item({ kind: "projekts", projekt_id: projekt.id, parent_id: items.first.id }, index + 1, title)
      end

      NavbarItem.global.where.not(id: items.map(&:id)).order(parent_id: :desc).each(&:destroy!)
    end

    # The topic page named in content.yml, right after "Projekte", as long as it is published.
    def navigation_landing_page_entry
      data = content.fetch("navigation_landing_page", {})
      return if data["slug"].blank?

      landing_page = SiteCustomization::Page.landing.published.find_by(slug: data["slug"])
      [{ kind: "landing_pages", linked_page_id: landing_page.id }, data["title"]] if landing_page
    end

    def nav_title(data)
      "#{data["name"]} (#{data["nav_title"]})"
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
      return if offset.blank?

      attributes = map_location_attributes(offset)
      pin = record.map_location || MapLocation.new(mappable: record)
      wanted = attributes.values_at(:latitude, :longitude).map { |value| value.round(6) }
      placed = pin.persisted? && [pin.latitude, pin.longitude].map { |value| value.to_f.round(6) } == wanted
      pin.update!(attributes) unless placed
      pins[pin] = !placed
      pin
    end

    # Every pin of this run, and whether it moved.
    def pins
      @pins ||= {}
    end

    # The crop of the map a card shows where an entry has no photo. Drawn here rather than in
    # the background job, so the cards are complete when the run ends; only for pins that moved
    # or still have no crop, because each one loads map tiles.
    def draw_card_images
      pins.each do |pin, moved|
        next unless pin.mappable_type.in?(MapLocation::CARD_IMAGE_MAPPABLES)
        next unless moved || !pin.card_image.attached?

        MapLocations::CardImageService.call(map_location: pin)
      end
    end

    # Categories (projekt labels) of a phase, switched on in its form.
    def seed_labels(phase, items)
      return [] if items.blank?

      phase_setting(phase, "feature.form.labels", "active")
      items.map do |item|
        label = find_translated(phase.projekt_labels, :name, item["name"]) ||
                phase.projekt_labels.new(name: item["name"])
        label.update!(color: item["color"], icon: item["icon"])
        label
      end
    end

    # What a proposal or investment shows besides its text: categories, photo, place.
    def dress_resource(resource, item, labels)
      wanted = item.fetch("labels", []).map { |index| labels[index] }
      resource.projekt_labels = wanted unless resource.projekt_labels.to_a == wanted
      place_pin(resource, item["offset"])
      attach_resource_image(resource, item["image"])
    end

    # The photo of a proposal, investment, report, event or place, marked as AI output when it
    # was generated. Attached once; a picture already there is left as it is.
    def attach_resource_image(record, filename)
      return if filename.blank? || record.image.present?

      path = DemoInstance::CONTENT_DIR.join("images", filename)
      return unless path.exist?

      image = ::Image.new(imageable: record, user: staff)
      generated = content.fetch("ai_generated_images", []).include?(filename)
      data = generated ? mark_ai_generated(image, path, filename) : path.binread

      file = Tempfile.new(["demo_image", File.extname(filename)], binmode: true)
      file.write(data)
      file.rewind
      image.attachment = ActionDispatch::Http::UploadedFile.new(tempfile: file, filename: filename,
                                                                type: "image/jpeg")
      image.ai_generated = generated
      image.save!
      record.association(:image).reset
    ensure
      file&.close!
    end

    def mark_ai_generated(image, path, filename)
      ::Images::MarkAiGeneratedService.call(
        image: image, data: path.binread, filename: filename, content_type: "image/jpeg",
        ai_system: AI_SYSTEM, ai_system_version: AI_MODEL
      ).data[:image_data]
    end
end
