# frozen_string_literal: true

# The comments of a person in the activity ("Mein Konto" and the public profile): tiles in the
# grid of the other entries. The words come first, the foot says what they answer and leads
# there. Decision: product-management/consul/design/galerie/nutzerkonto (05.12.2026).
class Comments::UserCommentsComponent < ApplicationComponent
  def initialize(comments:)
    @comments = comments
  end

  # Kind of the entry and its project, e.g. "Vorschlag · Stadtpark neu gestalten".
  def context(commentable)
    projekt = commentable.try(:projekt) unless commentable.is_a?(Projekt)

    [commentable.model_name.human, projekt&.name].compact_blank.join(" · ")
  end

  # The page of the entry, at the comment; the page of the comment alone where the entry has
  # no page of its own.
  def target(comment)
    helpers.polymorphic_path(comment.commentable, anchor: helpers.dom_id(comment))
  rescue NoMethodError, ActionController::UrlGenerationError
    helpers.comment_path(comment)
  end
end
