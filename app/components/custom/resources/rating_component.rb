# The foot of a card whose entry is rated in favour or against: two buttons of
# equal weight, each with its count. Unlike a support there is no goal and no
# way to take the vote back, only to change sides. Notes for whoever may not
# rate go in as the block.
class Resources::RatingComponent < ApplicationComponent
  ICONS = { agree: "fa-thumbs-up", disagree: "fa-thumbs-down" }.freeze

  attr_reader :choice, :fields, :sign_in_url, :html_id

  # choice: the side the visitor has taken (:agree, :disagree) or nil.
  # button: false where rating is switched off; the two counts then stand on their own
  def initialize(agree_count:, disagree_count:, agree_url:, disagree_url:, choice: nil, fields: {},
                 sign_in_url: nil, html_id: nil, button: true)
    @counts = { agree: agree_count, disagree: disagree_count }
    @urls = { agree: agree_url, disagree: disagree_url }
    @choice = choice
    @fields = fields
    @sign_in_url = sign_in_url
    @html_id = html_id
    @button = button ? true : false
  end

  def button?
    @button
  end

  def sides
    ICONS.keys
  end

  def count(side)
    @counts.fetch(side)
  end

  def url(side)
    @urls.fetch(side)
  end

  def chosen?(side)
    choice == side
  end

  def button_classes(side)
    class_names("dt-rate-button", "-#{side}", "-chosen": chosen?(side), "-static": !button?)
  end

  # The thumb of the side taken is filled.
  def icon(side)
    tag.i(class: [(chosen?(side) ? "fas" : "far"), ICONS.fetch(side)], aria: { hidden: true })
  end

  def title(side)
    t("votes.#{side}")
  end

  def count_text(side)
    rating_t("#{side}_count", count: count(side))
  end

  # What a screen reader hears once the answer to a click is in.
  def live_text
    return if choice.blank?

    rating_t("#{choice}_live", agree: count_text(:agree), disagree: count_text(:disagree))
  end

  def rating_t(key, **options)
    t("custom.shared.rating.#{key}", **options)
  end
end
