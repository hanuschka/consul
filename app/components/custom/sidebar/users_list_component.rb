class Sidebar::UsersListComponent < ApplicationComponent
  VISIBLE_USERS_LIMIT = 5

  # User#name reads through to the organization, so both associations are
  # needed to render one avatar row without a query per user.
  PRELOAD_ASSOCIATIONS = [
    :organization,
    { image: { attachment_attachment: :blob } }
  ].freeze

  def initialize(users:, limit: VISIBLE_USERS_LIMIT)
    @users = users
    @limit = limit
  end

  def render?
    visible_users.any?
  end

  def visible_users
    @visible_users ||=
      if @users.respond_to?(:includes)
        @users.includes(PRELOAD_ASSOCIATIONS).last(@limit)
      else
        @users.last(@limit).tap do |users|
          ActiveRecord::Associations::Preloader.new(records: users, associations: PRELOAD_ASSOCIATIONS).call
        end
      end
  end
end
