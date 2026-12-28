# The result of a budget on the projekt page (decided 04.12.2026, the winners as cards
# 05.12.2026): one line with what is spent and how many won, every winner a card with its
# picture, its place, its votes and its price, the others folded away with the reason why each
# did not win. A switch turns the cards into a list: one line per winner, with what of the
# budget is gone after it. The winners are the ones the budget marked; the reason replays the rule that
# marked them: the most voted first, each one while it fits into what is left.
# Decision and texts: product-management/consul/design/galerie/buergerhaushalt.
class Budgets::Results::ListComponent < ApplicationComponent
  include Resources::PlaceOnCard

  # The cards appear one after the other; from here on they come together, so that a long
  # list does not keep anyone waiting.
  LAST_STEP = 8
  # More winners than this stand closer together in the bar of the money.
  MANY_PIECES = 16
  # The cookie that keeps the view someone chose: "list", or the cards.
  VIEW_COOKIE = "budget_results_view".freeze

  attr_reader :budget, :heading, :investments

  # investments: the selected proposals of the heading, the most voted first (Budget::Result#investments)
  def initialize(budget, heading, investments)
    @budget = budget
    @heading = heading
    @investments = investments
  end

  private

    def compatible
      @compatible ||= investments.compatible.to_a
    end

    def incompatible
      @incompatible ||= investments.incompatible.to_a
    end

    def winners
      @winners ||= compatible.select(&:winner?)
    end

    # The others with the reason each did not win, in the order of their votes.
    def others
      @others ||= begin
        left = heading.price.to_i

        losers = compatible.filter_map do |investment|
          if investment.winner?
            left -= investment.price.to_i
            nil
          else
            [investment, reason_for(investment, left)]
          end
        end

        losers + incompatible.map { |investment| [investment, words("reason.incompatible")] }
      end
    end

    def reason_for(investment, left)
      if budget.show_money? && investment.price.to_i > left
        words("reason.money", rest: budget.formatted_amount(left))
      else
        words("reason.votes")
      end
    end

    def money?
      budget.show_money?
    end

    def shares?
      budget.show_percentage_values_only?
    end

    def spent
      winners.sum { |investment| investment.price.to_i }
    end

    def spent_text
      words("spent", spent: budget.formatted_number(spent), total: budget.formatted_amount(heading.price.to_i))
    end

    # What of the money no winner takes: the quiet end of the bar.
    def unspent
      [heading.price.to_i - spent, 0].max
    end

    def price_text(investment)
      budget.formatted_amount(investment.price.to_i)
    end

    def piece_title(investment)
      "#{investment.title}: #{price_text(investment)}"
    end

    def bar_classes
      ["budget-results--bar", "-pieces", ("-many" if winners.size > MANY_PIECES)].compact.join(" ")
    end

    def step(index)
      [index, LAST_STEP].min
    end

    def votes_of(investment)
      @votes ||= {}
      @votes[investment.id] ||= investment.total_ballot_votes.to_i
    end

    def votes_text(investment)
      if shares?
        words("share", share: helpers.number_with_precision(investment.total_ballot_votes_percentage,
                                                            precision: 0))
      else
        words("votes", count: votes_of(investment))
      end
    end

    # The number stands large on the card and counts up when the result opens
    # (custom/budget_results.js); the words after it stay as they are.
    def votes_tag(investment)
      text = votes_text(investment)
      number = text[/\A\d+/]
      return text if number.blank?

      safe_join([tag.strong(number, class: "budget-results--number js-count-up", data: { count: number }),
                 text.delete_prefix(number)])
    end

    def figures_text(investment)
      [votes_text(investment), (price_text(investment) if money?)].compact.join(" · ")
    end

    def vote_width(investment)
      width(votes_of(investment), most_votes)
    end

    def most_votes
      @most_votes ||= (compatible + incompatible).map { |investment| votes_of(investment) }.max.to_i
    end

    def cast
      heading.total_ballot_votes.to_i
    end

    def width(part, whole)
      return 0 unless whole.positive?

      [(part.to_f / whole * 100).round(2), 100].min
    end

    def stats_link?(investment)
      !shares? && can?(:read_stats, investment)
    end

    def stats_link(investment)
      return unless stats_link?(investment)

      link_to tag.i(class: "fas fa-chart-pie", "aria-hidden": true),
              read_stats_budget_investment_path(budget, investment),
              remote: true, class: "budget-results--stats",
              "aria-label": words("stats", title: investment.title),
              onclick: "$('#footer-content').addClass('show-loader');"
    end

    # A card carries a picture where the proposals of the phase may carry one, as the tiles
    # of the list do (Budgets::Investments::ListItemComponent).
    def picture?(investment)
      helpers.form_attached_image_visible?(investment)
    end

    def photo?(investment)
      helpers.show_image_thumbnail?(investment)
    end

    # The picture of the tile in the list, in the same cuts: the photo of the proposal, without
    # one the crop of the map of its place, without a place the picture of the project, and
    # the place of a picture where there is none of these.
    def picture(investment)
      image = investment.image
      fallback = projekt_image

      Shared::ResourceImageComponent.new(
        image_url: cut(image, Resources::ListItemComponent::IMAGE_THUMB_SIZE),
        image_url_2x: cut(image, Resources::ListItemComponent::IMAGE_THUMB_SIZE_2X),
        image_placeholder_icon_class: "fa-euro-sign",
        resource: investment,
        ai_generated: image&.ai_generated?,
        credits: (image&.credits if photo?(investment)),
        map_image: map_crop(investment),
        map_marker: card_marker_by_topics(investment),
        fallback_image_url: cut(fallback, Resources::ListItemComponent::IMAGE_THUMB_SIZE),
        fallback_image_url_2x: cut(fallback, Resources::ListItemComponent::IMAGE_THUMB_SIZE_2X),
        fallback_credits: fallback&.credits
      )
    end

    # The crop of the map stands in for a photo; behind a photo the card shows none.
    def map_crop(investment)
      card_map_image(investment) unless photo?(investment)
    end

    def projekt_image
      return @projekt_image if defined?(@projekt_image)

      projekt = budget.projekt
      @projekt_image = (projekt.image if projekt.present? && helpers.show_image_thumbnail?(projekt))
    end

    def cut(image, size)
      return if image.blank?

      image.attachment_variant(resize_to_fill: size, saver: { quality: 85 }, format: "jpeg")
    end

    # The credit of a map crop is not printed on the card: one line below the cards names it
    # once (custom/map_credits.js), as below the tiles of a list.
    def map_credit_data(investment)
      crop = map_crop(investment) if picture?(investment)
      credit = crop&.metadata&.[]("attribution")
      return {} if credit.blank?

      {
        map_credit: credit,
        map_credit_html: sanitize(crop.metadata["attribution_html"].presence || ERB::Util.html_escape(credit),
                                  tags: %w[a], attributes: %w[href title]),
        map_credit_label: t("components.shared.map_credits.label")
      }
    end

    def row_attributes(investment, index)
      {
        id: dom_id(investment),
        class: ["budget-results--row", ("-plain" unless picture?(investment))].compact.join(" "),
        style: "--i: #{step(index)}",
        data: { piece: index }.merge(map_credit_data(investment))
      }
    end

    # The view someone chose last: the cards, or the list with the count of the budget.
    def list?
      winners.any? && helpers.cookies[VIEW_COOKIE] == "list"
    end

    def root_classes
      ["budget-results", "js-budget-results", ("-as-list" if list?)].compact.join(" ")
    end

    # One button, two halves, as above a list (Resources::List::ToolbarComponent): the half of
    # the view in use is dark, the name of the button says where a click leads.
    def view_switch
      to_list = t("custom.accessibility.shared.switch-view-button.to-list")
      to_tile = t("custom.accessibility.shared.switch-view-button.to-tile")
      label = list? ? to_tile : to_list

      tag.button(type: "button", class: "resources-list--switch-view-button js-budget-results-view",
                 title: label, "aria-label": label,
                 data: { label_to_list: to_list, label_to_tile: to_tile, cookie: VIEW_COOKIE }) do
        safe_join([view_half("tiles", "fa-th-large", !list?), view_half("list", "fa-bars", list?)])
      end
    end

    def view_half(mode, icon, in_use)
      tag.span(tag.i(class: "fas #{icon}", "aria-hidden": true),
               class: ["resources-list--switch-view-option", ("-in-use" if in_use)].compact.join(" "),
               data: { view_mode: mode })
    end

    # What of the budget is gone after each winner, the most voted first.
    def running
      @running ||= winners.each_with_object([]) do |investment, sums|
        sums << (sums.last.to_i + investment.price.to_i)
      end
    end

    # The count of a line: what is gone after this winner, the figure strong.
    def running_tag(index)
      figure = budget.formatted_number(running[index])
      text = words("spent", spent: figure, total: budget.formatted_amount(heading.price.to_i))
      before, found, after = text.partition(figure)
      return text if found.blank?

      safe_join([before, tag.strong(figure), after])
    end

    # The bar of a line: quiet what went before, strong what this winner takes.
    def before_width(index)
      width(running[index] - winners[index].price.to_i, heading.price.to_i)
    end

    def own_width(index)
      [width(winners[index].price.to_i, heading.price.to_i), 100 - before_width(index)].min.round(2)
    end

    def words(key, **options)
      t("custom.budgets.results.#{key}", **options)
    end
end
