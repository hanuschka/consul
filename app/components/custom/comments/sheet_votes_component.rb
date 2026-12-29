# frozen_string_literal: true

# The rating of a comment on the comment sheet: approval and rejection as two small pills,
# each with its count. The side the visitor took is marked. Who may not rate sees the
# counts all the same.
class Comments::SheetVotesComponent < Comments::VotesComponent
  private

    def chosen?(side)
      (side == :up ? thumb_up_class : thumb_down_class).present?
    end

    def pill_classes(side)
      ["dt-comment-vote", "-#{side}", ("-on" if chosen?(side))].compact.join(" ")
    end
end
