# frozen_string_literal: true

# The side column of a detail page, the same for proposals, budget investments, ideas and
# deficiency reports. First one card with who brought the entry in, where its support stands,
# who may take part and the way to share it; on a phone the support leaves that card for a slim bar at the lower
# edge. Then what everybody may open (community, video, related content, documents), then
# what the author may do with the entry, then following and reporting, and last what the
# administration may do.
#
# A page hands in what its module offers; the order, the look and the conditions every module
# shares (signed in, not a guest) live here.
class ResourcePage::AsideComponent < ApplicationComponent
  # A card of the module itself, above everything else (where a poll stands, for example).
  renders_one :lead
  # The short facts of the entry, first in the action card (a Vorhaben at a glance).
  renders_one :summary
  # The support area of the module: a button, a rating, a ballot or only a count.
  renders_one :support
  # What the module adds to the first card, between the support and the sharing. Unlike the
  # support it stays in the card on a phone.
  renders_one :module_area
  # Cards of the module right after the action card, the most important first (the contact
  # person of a Vorhaben, its links); ResourcePage::CardComponent where they have rows.
  renders_one :cards
  # What the author may do with the entry: one row each, a sign in front. What takes the
  # entry away (danger) stands last in the page that hands it in. The word stays short;
  # who does not see the heading of the card hears it after the word.
  renders_many :own_links, ->(url:, text:, icon:, danger: false, **options) do
    ResourcePage::RowComponent.new(url: url, text: text, icon: icon, danger: danger,
                                   suffix: ": #{own_heading}", **options)
  end
  # A sentence below those rows, e.g. what deactivating does.
  renders_one :own_note
  # What the administration may do with the entry.
  renders_one :admin

  attr_reader :resource, :date, :support_title, :share

  delegate :current_user, :can?, :show_flag_action?, :show_unflag_action?,
           :show_related_contents_block?, :find_or_build_follow, :sanitize_and_auto_link, to: :helpers

  # date:          when the entry came in, for the author line
  # support_title: the name of the support area, for who does not see the button
  # share:         the locals of shared/social_share, nil where the module does not offer it
  # community:     the community of the entry is open to the visitor
  # video_link:    the phase offers the video as a link here instead of in the sheet
  # documents:     the module shows attached documents
  # follow:        the phase offers to follow the entry
  # report:        the phase offers to report the entry
  # author:        false where the page names nobody, although the entry has an author
  # own_title:     the heading of the author's card where "Ihr Beitrag" does not fit
  # conditions:    false where the page says elsewhere who may take part (the poll page)
  # own_staff_only: only staff rights show the author's card, so the user view hides it
  def initialize(resource:, date: nil, support_title: nil, share: nil, community: false,
                 video_link: false, documents: false, follow: false, report: false, author: true,
                 own_title: nil, conditions: true, own_staff_only: false)
    @own_title = own_title
    @own_staff_only = own_staff_only
    @conditions = conditions
    @resource = resource
    @date = date
    @support_title = support_title
    @share = share
    @community = community
    @video_link = video_link
    @documents = documents
    @follow = follow
    @report = report
    @author = author
  end

  def show_author?
    @author && !resource.try(:submitted_anonymously?) && resource.try(:author).present?
  end

  def share?
    share.present?
  end

  def action_card?
    show_author? || summary? || support? || conditions? || module_area? || share?
  end

  # Who may take part, below the support: for every entry whose phase still runs.
  def conditions
    @conditions_part ||= ResourcePage::ConditionsComponent.new(resource: resource, side: true)
  end

  def conditions?
    @conditions && conditions.render?
  end

  def own_heading
    @own_title.presence || t("custom.shared.detail.own_entry")
  end

  def community?
    @community && resource.try(:community).present?
  end

  # The working group of the entry: one card with one row that leads to its topics. Without
  # a topic the row invites whoever may bring one in; nobody else sees the card then.
  def community_card?
    community? && (community_topics_count.positive? || can?(:create_topic, resource.community))
  end

  def community_topics_count
    @community_topics_count ||= resource.community.topics.count
  end

  def community_row
    if community_topics_count.positive?
      { url: community_path(resource.community), text: t("custom.community.card.topics"),
        count: community_topics_count }
    else
      { url: new_community_topic_path(resource.community), text: t("custom.community.card.first_topic") }
    end
  end

  def video_link?
    @video_link && resource.try(:video_url).present?
  end

  def related_content?
    resource.respond_to?(:related_contents) && resource.respond_to?(:projekt_phase) &&
      show_related_contents_block?(resource)
  end

  def documents?
    @documents && resource.try(:documents).present?
  end

  def signed_in_citizen?
    current_user.present? && !current_user.guest?
  end

  def follow?
    @follow && signed_in_citizen?
  end

  def report?
    @report && !current_user&.guest? &&
      (show_flag_action?(resource) || show_unflag_action?(resource))
  end
end
