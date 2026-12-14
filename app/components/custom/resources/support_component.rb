# frozen_string_literal: true

# The support area of a card: one wide button that carries the count and, where
# a goal is set, a line and a bar above it that say how far the support has
# come. A module hands in its numbers, its addresses and the words of its
# button; the look, the states and all other texts are the same everywhere.
# Notes for whoever may not support go in as the block.
class Resources::SupportComponent < ApplicationComponent
  # What a module asks before the support, above the button (the points of a budget).
  renders_one :lead

  attr_reader :count, :needed, :vote_url, :unvote_url, :button_text, :fields, :share, :sign_in_url,
              :html_id, :goal_hint, :unvote_method, :form_id, :icon

  # needed:      the supports a goal asks for; none means no goal, the button carries the count
  # button:      false where supporting is switched off; the count then stands on its own
  # fields:      hidden fields that travel with the support and the withdrawal
  # share:       { title:, url: } of the entry, offered once it is supported
  # sign_in_url: for visitors who have to sign in first; the button becomes a link there
  # html_id:     where the answer replaces the area itself instead of what holds it
  # unvote_method: how the withdrawal is sent where a module deletes the vote
  # form_id:     the id of the form of the support, for a field of the lead that belongs to it
  # words:       the texts of another kind of vote (:cast_vote in a ballot) instead of a support
  # icon:        the symbol of the offer, none where the words stand alone
  # show_count:  false where a phase keeps the count to itself
  # disabled:    the button stays in sight but out of reach; the block says why
  def initialize(count:, voted:, vote_url:, unvote_url:, button_text:, undo_text: nil, needed: nil,
                 goal_hint: nil, button: true, fields: {}, share: nil, sign_in_url: nil, html_id: nil,
                 unvote_method: :post, form_id: nil, words: nil, icon: "far fa-thumbs-up",
                 show_count: true, disabled: false)
    @count = count.to_i
    @voted = voted ? true : false
    @vote_url = vote_url
    @unvote_url = unvote_url
    @button_text = button_text
    @undo_text = undo_text
    @needed = needed.to_i
    @goal_hint = goal_hint
    @button = button ? true : false
    @fields = fields
    @share = share
    @sign_in_url = sign_in_url
    @html_id = html_id
    @unvote_method = unvote_method
    @form_id = form_id
    @words = words
    @icon = icon
    @show_count = show_count ? true : false
    @disabled = disabled ? true : false
  end

  def show_count?
    @show_count
  end

  def disabled?
    @disabled
  end

  def voted?
    @voted
  end

  def button?
    @button
  end

  def goal?
    needed.positive?
  end

  def form_options
    { id: form_id } if form_id.present?
  end

  def goal_reached?
    count >= needed
  end

  # The row of the card: the button and, once supported, the way to share.
  def row?
    button? || voted?
  end

  # With a goal the line above the button carries the count.
  def count_in_button?
    !goal? && show_count?
  end

  def progress
    return 0 unless count.positive?

    [(count * 100.0 / needed).floor, 100].min
  end

  def goal_texts
    { count: number_with_delimiter(count), needed: number_with_delimiter(needed) }
  end

  # What a screen reader hears for the bar; the words above it are for the eye.
  def goal_label
    support_t(goal_reached? ? "quorum_reached_label" : "quorum_label", **goal_texts)
  end

  def undo_text
    @undo_text.presence || support_t("unsupport")
  end

  def supports_text
    support_t("supports_count", count: count)
  end

  # What a screen reader hears once the response has redrawn the button.
  def live_text
    return support_t(voted? ? "supported_plain_live" : "unsupported_plain_live") unless show_count?

    support_t(voted? ? "supported_live" : "unsupported_live", supports: supports_text)
  end

  def share_text
    t("custom.proposals.vote_share.share_button")
  end

  # Another kind of vote brings its own words and falls back on those of a support.
  def support_t(key, **options)
    return t("custom.shared.support.#{key}", **options) if @words.blank?

    t("custom.shared.#{@words}.#{key}", **options, default: :"custom.shared.support.#{key}")
  end
end
