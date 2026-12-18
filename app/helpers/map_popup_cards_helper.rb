# What the popup of a map marker shows (App.MapPopupCard in
# custom/map_popup_card.js): one card for every module, a small version of the
# tiles of the lists. This is the one place that knows which parts the card of
# a module has; the script only lays them out. Texts go out as typed, the card
# escapes them. Only the keys ending in _html are markup, rendered and
# sanitised here.
#
#   title, url            the entry; without a url the title is plain text
#   image                 { url, ai_label_html, credit_html, cover_video }: cover_video
#                         marks a still frame of the cover video
#   pills                 [{ text, color, icon, icon_style, dot }] over the image
#   eyebrow               { text, icon, color }: the line above the title
#   text, text_full       the short text; text_full shows all of it
#   rows                  [{ icon, label, text, href, external }]: lines with a symbol
#   details               [{ label, value }]: whatever else an entry carries
#   chips, chips_label    [{ text, icon, kind, background, color }]
#   author                { name, date }
#   vote                  the state of the support or rating (map_popup_vote)
#   more_label            the button at the bottom (more_short_label next to a support or
#                         rating), close_label the close button
module MapPopupCardsHelper
  MAP_POPUP_TEXT_LENGTH = 160
  MAP_POPUP_CHIPS = 3
  MAP_POPUP_CONTACT_ICONS = { "phone" => "phone", "email" => "envelope", "url" => "globe" }.freeze

  def map_popup_card(record)
    card = case record
           when Proposal then map_popup_proposal_card(record)
           when Idea then map_popup_idea_card(record)
           when DeficiencyReport then map_popup_deficiency_report_card(record)
           when Budget::Investment then map_popup_investment_card(record)
           when Projekt then map_popup_projekt_card(record)
           when MunicipalPlan then map_popup_municipal_plan_card(record)
           when Offer then map_popup_offer_card(record)
           when ProjektPointOfInterestPin then map_popup_point_of_interest_card(record)
           when MasterportalPin then map_popup_masterportal_pin_card(record)
           end
    return if card.blank?

    if card[:url].present?
      card[:more_label] = t("custom.map.popup.more")
      card[:more_short_label] = t("custom.map.popup.more_short")
    end
    card[:close_label] = t("custom.map.popup.close")
    card.compact_blank
  end

  private

    def map_popup_proposal_card(proposal)
      {
        type: "proposal",
        id: proposal.id,
        title: proposal.title,
        url: proposal_path(proposal, projekt_phase_id: proposal.projekt_phase_id),
        image: map_popup_proposal_image(proposal),
        eyebrow: map_popup_projekt_eyebrow(proposal.projekt),
        text: map_popup_text(proposal.description),
        chips: map_popup_topic_chips(proposal) + map_popup_sentiment_chips(proposal),
        author: (map_popup_author(proposal, date: proposal.published_at) unless proposal.submitted_anonymously?),
        vote: map_popup_proposal_vote(proposal)
      }
    end

    def map_popup_idea_card(idea)
      {
        type: "idea",
        id: idea.id,
        title: idea.title,
        url: idea_path(idea),
        image: map_popup_image(idea.image),
        text: map_popup_text(idea.description),
        author: map_popup_author(idea, date: idea.created_at),
        vote: map_popup_idea_vote(idea)
      }
    end

    def map_popup_deficiency_report_card(report)
      category = report.category

      {
        type: "deficiency_report",
        id: report.id,
        title: report.title,
        url: deficiency_report_path(report),
        image: map_popup_image(report.image),
        pills: map_popup_status_pills(report),
        eyebrow: (map_popup_category_eyebrow(category) if category.present?),
        text: map_popup_text(report.description),
        rows: [{ icon: "calendar-alt",
                 text: t("custom.map.popup.reported_on", date: l(report.created_at, format: :date_only)) }],
        author: map_popup_author(report),
        vote: map_popup_deficiency_report_vote(report)
      }
    end

    def map_popup_investment_card(investment)
      {
        type: "investment",
        id: investment.id,
        title: investment.title,
        url: budget_investment_path(investment.budget, investment),
        image: map_popup_image(investment.image),
        pills: map_popup_status_pills(investment),
        eyebrow: map_popup_projekt_eyebrow(investment.budget.projekt),
        text: map_popup_text(investment.description),
        chips: map_popup_topic_chips(investment) + map_popup_sentiment_chips(investment),
        author: map_popup_author(investment, date: investment.created_at)
      }
    end

    # A project that takes part elsewhere leads there and names no phases, like its tile.
    def map_popup_projekt_card(projekt)
      page = projekt.page
      external = projekt_option(projekt, "general.external_participation_link").presence
      phases = external ? [] : projekt.active_and_visible_projekt_phases.to_a
      tag = projekt.tags.min_by { |projekt_tag| [projekt_tag.name.to_s, projekt_tag.id] }
      duration = format_date_range(projekt.total_duration_start, projekt.total_duration_end).presence ||
                 t("custom.projekts.list_item.ongoing")

      {
        type: "projekt",
        id: projekt.id,
        title: page&.title.presence || projekt.title,
        url: external || page&.url || projekt_path(projekt),
        url_external: external.present?,
        image: map_popup_image(projekt.image),
        pills: [{ text: duration, icon: "clock", icon_style: "far" }],
        eyebrow: ({ text: tag.name } if tag.present?),
        text: map_popup_text(page&.subtitle),
        chips: map_popup_limited_chips(
          phases.map { |phase| { text: phase.title, icon: map_popup_icon_name(phase_icon_class(phase)), kind: "phase" } }
        ),
        chips_label: (t("custom.map.popup.running_phases") if phases.any?)
      }
    end

    def map_popup_municipal_plan_card(plan)
      updated_on = plan.content_updated_at&.to_date

      {
        type: "municipal_plan",
        id: plan.id,
        title: plan.title,
        url: municipal_plan_path(plan),
        image: (map_popup_image(plan.image) if municipal_plans_images?),
        image_area: ("none" unless municipal_plans_images?),
        eyebrow: map_popup_names_eyebrow(plan.sorted_topic_names),
        rows: [
          map_popup_row("map-marker-alt", "place", plan.sorted_district_names.join(", ")),
          map_popup_row("calendar-alt", "date", (l(updated_on, format: "%d.%m.%Y") if updated_on))
        ].compact,
        chips: plan.badges.map do |badge|
          { text: t("custom.municipal_plans.badges.#{badge}"),
            icon: MunicipalPlans::BadgesComponent::ICONS.fetch(badge, "circle"), kind: "badge" }
        end
      }
    end

    def map_popup_offer_card(offer)
      names = ->(kind) { offer.categories_of(kind).map(&:name).compact_blank }
      social_area_label = t("activerecord.attributes.offer/category.kinds.social_area")

      {
        type: "offer",
        id: offer.id,
        title: offer.title,
        url: offer_path(offer),
        image: (map_popup_image(offer.image) if offers_images?),
        image_area: ("none" unless offers_images?),
        eyebrow: map_popup_names_eyebrow(names.call(:offer_type)),
        text: map_popup_text(offer.short_description),
        rows: [
          ({ icon: "map-marker-alt", label: social_area_label, text: names.call(:social_area).join(", ") } if
            names.call(:social_area).any?),
          (map_popup_offer_provider_row(offer.provider) if offer.provider&.name.present?)
        ].compact
      }
    end

    # The logo of the provider stands in place of the building icon where there is one.
    def map_popup_offer_provider_row(provider)
      logo = provider.logo

      { icon: "building", image: (url_for(logo.variant(:logo)) if logo),
        label: Offer.human_attribute_name(:provider), text: provider.name }.compact
    end

    # A point of interest shows only what is filled in and has no page of its own. A pin
    # without a title is called by its category, which then needs no line of its own.
    def map_popup_point_of_interest_card(pin)
      category = pin.projekt_point_of_interest_category
      title = pin.title.presence

      {
        type: "point_of_interest",
        id: pin.id,
        title: title || category&.name.presence || t("custom.map.popup.place"),
        image: map_popup_image(pin.image),
        eyebrow: (map_popup_category_eyebrow(category) if title && category&.name.present?),
        rows: [map_popup_row("map-marker-alt", "address", pin.address)].compact,
        text: pin.description.presence,
        text_full: true,
        vote: map_popup_pin_vote(pin)
      }
    end

    # The address and the ways to get in touch stand as lines with a symbol, whatever else
    # the source carries follows as a short list.
    def map_popup_masterportal_pin_card(pin)
      contacts, others = pin.popup_data.partition do |row|
        row["key"] == "ADDRESS" || MAP_POPUP_CONTACT_ICONS.key?(row["type"])
      end

      {
        type: "masterportal_pin",
        id: pin.id,
        image_area: "none",
        title: pin.associated_record.try(:title).presence || pin.title,
        url: pin.associated_resource_url,
        eyebrow: ({ text: pin.masterportal_collection.name } if pin.masterportal_collection&.name.present?),
        rows: contacts.map { |row| map_popup_contact_row(row) },
        details: others.map { |row| { label: row["label"], value: row["value"] } }
      }
    end

    def map_popup_image(image)
      return unless image&.attachment&.attached?

      variant = image.attachment_variant(
        resize_to_fill: MapLocation::MAP_POPUP_STANDARD_IMAGE_SIZE,
        format: "jpeg",
        saver: { interlace: "JPEG", quality: 80 }
      )

      { url: url_for(variant), ai_label_html: ai_image_label_html(image),
        credit_html: image_credit_html(image) }.compact
    end

    # A proposal without an image shows a still frame of its cover video.
    def map_popup_proposal_image(proposal)
      map_popup_image(proposal.image) || map_popup_cover_video_image(proposal.cover_video)
    end

    def map_popup_cover_video_image(cover_video)
      still_frame = cover_video&.still_frame(
        resize_to_fill: MapLocation::MAP_POPUP_STANDARD_IMAGE_SIZE, format: "jpeg"
      )

      { url: url_for(still_frame), cover_video: true } if still_frame
    end

    # The words of a formatted text, without its markup, as far as a card has room for.
    def map_popup_text(html)
      spaced = html.to_s.gsub(%r{</(p|div|li|h\d)>|<br\s*/?>}i) { |tag| "#{tag} " }

      Nokogiri::HTML.fragment(spaced).text.squish.truncate(MAP_POPUP_TEXT_LENGTH).presence
    end

    def map_popup_projekt_eyebrow(projekt)
      name = projekt&.page&.title.presence || projekt&.title

      { text: name } if name.present?
    end

    def map_popup_category_eyebrow(category)
      { text: category.name, icon: category.icon.presence || "circle", color: category.color.presence }
    end

    def map_popup_names_eyebrow(names)
      { text: names.first(2).join(" · ") } if names.any?
    end

    def map_popup_row(icon, label_key, text)
      { icon: icon, label: t("custom.map.popup.rows.#{label_key}"), text: text } if text.present?
    end

    # A link only where the value can be one; a web address is shown without its protocol.
    def map_popup_contact_row(row)
      value = row["value"].to_s.strip

      case row["type"]
      when "email"
        { icon: "envelope", label: row["label"], text: value, href: "mailto:#{value}" }
      when "phone"
        { icon: "phone", label: row["label"], text: value, href: "tel:#{value.gsub(/[^\d+]/, "")}" }
      when "url"
        href = value.match?(%r{\Ahttps?://}i) ? value : "https://#{value}"

        { icon: "globe", label: row["label"], text: href.sub(%r{\Ahttps?://}i, "").chomp("/"), href: href,
          external: true }
      else
        { icon: "map-marker-alt", label: row["label"], text: value }
      end
    end

    # The same pills the tile wears over its image, without the sentiment: that one stands
    # with the topics.
    def map_popup_status_pills(resource)
      Resources::PillsComponent.new(resource: resource).pills.select { |pill| pill.kind == :status }.map do |pill|
        style, icon = pill.icon.to_s.split

        {
          text: pill.text.presence || t(pill.key, **(pill.options || {})),
          color: pill.color.presence,
          icon: (map_popup_icon_name(icon) if icon),
          icon_style: style,
          dot: pill.dot ? true : false
        }.compact
      end
    end

    def map_popup_icon_name(icon_class)
      icon_class.to_s.split.last.to_s.delete_prefix("fa-").presence
    end

    def map_popup_topic_chips(resource)
      return [] unless resource.labels_available?

      map_popup_limited_chips(
        resource.projekt_labels.map { |label| { text: label.name, icon: label.icon.presence, kind: "topic" }.compact }
      )
    end

    def map_popup_sentiment_chips(resource)
      sentiment = resource.sentiment
      return [] if sentiment.blank?

      [{ text: sentiment.name, background: sentiment.color, color: pick_text_color(sentiment.color),
         kind: "sentiment" }]
    end

    # A card has room for a few chips; the rest is counted.
    def map_popup_limited_chips(chips)
      return chips if chips.size <= MAP_POPUP_CHIPS

      chips.first(MAP_POPUP_CHIPS) +
        [{ text: "+#{chips.size - MAP_POPUP_CHIPS}",
           label: t("custom.map.popup.more_chips", count: chips.size - MAP_POPUP_CHIPS), kind: "more" }]
    end

    # Name and date as on the line of the author of a tile (Resources::ListItem::AuthorComponent);
    # a card is too small for the picture.
    def map_popup_author(resource, date: nil)
      return if resource.author.blank?

      {
        name: resource.author_name,
        date: ("#{t("custom.shared.author.submitted_on")} #{l(date, format: :date_only)}" if date.present?)
      }.compact
    end

    # The state of a support or rating, and all the popup needs to change it.
    #
    #   kind         "rating" (in favour and against) or "support" (one button, with a goal)
    #   up, down     the counts as numbers, up_text/down_text as shown
    #   mine         the side the visitor has taken: "up", "down" or nil
    #   interactive  false where there is nothing to do any more: the counts stand alone
    #   can_vote     false sends a click to the reason (reason_html, sign_in_url) instead
    #   urls         where a click goes: up, down, undo; without undo a side is only changed
    #   transport    "script": the answer redraws the tiles of the page, as a click on a tile
    #                does; "json": a request with the side as json
    #   refresh_url  the popup data, read again after every click
    #   holder       where the tile of the entry keeps its buttons; their hidden fields travel
    #                with the click, so the answer keeps the look of the tile
    def map_popup_vote(kind:, up:, refresh_url:, urls:, down: nil, mine: nil, needed: nil, interactive: true,
                       reason_html: nil, sign_in_url: nil, transport: "script", fields: {}, holder: nil,
                       labels: {}, support_text: nil)
      texts = if kind == "rating"
                map_popup_rating_texts(up, down)
              else
                map_popup_support_texts(up, needed, mine, support_text: support_text)
              end

      {
        kind: kind,
        up: up,
        down: down,
        mine: mine,
        needed: needed,
        interactive: interactive,
        can_vote: reason_html.blank?,
        reason_html: reason_html,
        sign_in_url: sign_in_url,
        urls: urls.compact,
        transport: transport,
        fields: fields,
        holder: holder,
        refresh_url: refresh_url,
        labels: {
          failed: t("custom.shared.support.support_failed"),
          back: t("custom.map.popup.vote.back"),
          sign_in: t("custom.map.popup.vote.sign_in"),
          reason: t("custom.map.popup.vote.reason")
        }.merge(texts).merge(labels)
      }.compact
    end

    def map_popup_rating_texts(up, down)
      {
        group: t("custom.shared.rating.group"),
        up: "#{t("votes.agree")}. #{t("custom.shared.rating.agree_count", count: up)}.",
        down: "#{t("votes.disagree")}. #{t("custom.shared.rating.disagree_count", count: down.to_i)}.",
        up_text: number_with_delimiter(up),
        down_text: number_with_delimiter(down.to_i)
      }
    end

    # support_text: the name a phase gives its support button (support_button_text)
    def map_popup_support_texts(count, needed, mine, support_text: nil)
      action = if mine
                 t("custom.shared.support.unsupport_title")
               else
                 support_text.presence || t("custom.map.popup.vote.support")
               end
      words = if needed
                t("custom.shared.support.quorum_label", count: number_with_delimiter(count),
                                                         needed: number_with_delimiter(needed))
              else
                t("custom.shared.support.supports_count", count: count)
              end

      {
        group: t("custom.map.popup.vote.support_group"),
        up: "#{action}. #{words}.",
        up_text: number_with_delimiter(count),
        goal_text: (t("custom.map.popup.vote.of_needed", needed: number_with_delimiter(needed)) if needed)
      }.compact
    end

    # The support or the rating of a proposal, as its phase offers it (Proposals::NewVotesComponent).
    def map_popup_proposal_vote(proposal)
      phase = proposal.projekt_phase
      return unless phase.present? && projekt_phase_feature?(phase, "resource.allow_voting")

      rating = projekt_phase_feature?(phase, "resource.enable_up_and_down_voting")
      supported = current_user&.voted_up_for?(proposal)
      mine = if rating
               { true => "up", false => "down" }[current_user&.voted_as_when_voted_for(proposal)]
             elsif supported
               "up"
             end
      problem = phase.permission_problem(current_user, location: :votes_component)
      blocked = problem.present? && !supported && !phase.conditional_vote_possible_for?(current_user)

      map_popup_vote(
        kind: rating ? "rating" : "support",
        up: rating ? proposal.cached_votes_up : proposal.total_votes,
        down: (proposal.cached_votes_down if rating),
        mine: mine,
        needed: (proposal.custom_votes_needed_for_success if !rating &&
                 projekt_phase_feature?(phase, "resource.quorum_for_proposals")),
        interactive: !proposal.archived?,
        reason_html: map_popup_vote_reason(problem: (problem if blocked), phase: phase),
        sign_in_url: (new_user_session_path if blocked && problem.in?(%i[not_logged_in guest_not_logged_in])),
        urls: { up: vote_proposal_path(proposal, value: "yes"),
                down: (vote_proposal_path(proposal, value: "no") if rating),
                undo: (unvote_proposal_path(proposal) unless rating) },
        fields: { show_share_popup: true },
        holder: Proposals::NewVotesComponent.holders_selector(proposal),
        support_text: (phase.support_button_text unless rating),
        refresh_url: json_data_proposal_path(proposal)
      )
    end

    def map_popup_idea_vote(idea)
      supported = current_user.present? && current_user.voted_up_for?(idea)
      allowed = supported ? can?(:unvote, idea) : can?(:vote, idea)

      map_popup_vote(
        kind: "support",
        up: idea.cached_votes_up,
        needed: idea.votes_needed_for_success,
        mine: ("up" if supported),
        interactive: current_user.present? ? allowed : idea.status == "active",
        reason_html: (map_popup_sign_in_reason unless current_user),
        sign_in_url: (new_user_session_path unless current_user),
        urls: { up: vote_idea_path(idea, value: "yes"), undo: unvote_idea_path(idea) },
        holder: "##{dom_id(idea, :support)}",
        refresh_url: json_data_idea_path(idea)
      )
    end

    # In favour and against, where the module offers it (DeficiencyReports::VotesComponent).
    def map_popup_deficiency_report_vote(report)
      return unless deficiency_reports_feature?("allow_voting")

      reason = if current_user.blank?
                 map_popup_sign_in_reason
               elsif !report.votable_by?(current_user)
                 map_popup_vote_reason(problem: nil, phase: nil) ||
                   ERB::Util.html_escape(t("custom.map.popup.vote.not_possible"))
               end

      map_popup_vote(
        kind: "rating",
        up: report.cached_votes_up,
        down: report.cached_votes_down,
        mine: { true => "up", false => "down" }[current_user&.voted_as_when_voted_for(report)],
        reason_html: reason,
        sign_in_url: (new_user_session_path unless current_user),
        urls: { up: polymorphic_path(report, action: :vote, value: "yes"),
                down: polymorphic_path(report, action: :vote, value: "no") },
        fields: { card: true },
        holder: "##{dom_id(report)}_votes",
        refresh_url: json_data_deficiency_report_path(report)
      )
    end

    # The thumbs of a point of interest (PinRatingsHelper#pin_rating_data), in the shape
    # every card uses.
    def map_popup_pin_vote(pin)
      rating = pin_rating_data(pin, current_user)
      return if rating.blank?

      labels = rating[:labels]
      problem = pin.projekt_phase.rating_permission_problem(current_user)

      map_popup_vote(
        kind: "rating",
        up: rating[:up],
        down: (rating[:down] unless rating[:up_only]),
        mine: rating[:mine],
        reason_html: (rating[:reason_html] unless rating[:can_rate]),
        sign_in_url: (new_user_session_path if problem.in?(%i[not_logged_in guest_not_logged_in])),
        urls: { up: rating[:url], down: (rating[:url] unless rating[:up_only]), undo: rating[:url] },
        transport: "json",
        refresh_url: json_data_projekt_point_of_interest_pin_path(pin),
        labels: { group: t("custom.shared.rating.group"), failed: labels["failed"],
                  up: "#{labels["up"]}: #{rating[:up]}", down: "#{labels["down"]}: #{rating[:down]}" }
      )
    end

    # Why somebody cannot take part, with the links that help. Organisations never vote.
    def map_popup_vote_reason(problem:, phase:)
      return ERB::Util.html_escape(t("votes.organizations")) if current_user&.organization?

      pin_rating_problem_html(problem, phase) if problem.present? && phase.present?
    end

    def map_popup_sign_in_reason
      sanitize(t("custom.users.login_to_vote", signin: link_to_signin, signup: link_to_signup))
    end
end
