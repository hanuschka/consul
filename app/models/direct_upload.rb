class DirectUpload
  include ActiveModel::Validations
  include ActiveModel::Conversion
  extend ActiveModel::Naming

  attr_accessor :resource, :resource_type, :resource_id,
                :relation, :resource_relation,
                :attachment, :cached_attachment, :user

  validates :attachment, :resource_type, :resource_relation, :user, presence: true
  validate :parent_resource_attachment_validations,
           if: -> { attachment.present? && resource_type.present? && resource_relation.present? && user.present? }

  def initialize(attributes = {})
    attributes.each do |name, value|
      send("#{name}=", value)
    end

    if @resource_type.present? && @resource_relation.present? && (@attachment.present? || @cached_attachment.present?)
      @resource = @resource_type.constantize.find_or_initialize_by(id: @resource_id)

      # Refactor
      @relation = if @resource.respond_to?(:images) &&
                     ((@attachment.present? && !@attachment.content_type.match(/pdf/)) || @cached_attachment.present?)
                    @resource.images.send("build", relation_attributtes)
                  elsif relation_reflection.macro == :has_one
                    build_single_relation
                  else
                    @resource.send(@resource_relation).build(relation_attributtes)
                  end

      @relation.user = user
    end
  end

  def save_attachment
    @relation.attachment.blob.save!
    @relation.attachment_changes["attachment"].upload
  end

  def persisted?
    false
  end

  private

    def relation_reflection
      @resource.class.reflections[@resource_relation]
    end

    # Building through the association of a stored record deletes the file that record
    # holds at once (has_one, dependent: :destroy): long before the form is saved, and for
    # good when the upload fails or the form is left. The upload for a stored record is
    # therefore built next to it, saving the form puts it in place.
    def build_single_relation
      owner = relation_reflection.options[:as]

      if @resource.persisted? && owner.present?
        relation_reflection.klass.new({ owner => @resource }.merge(relation_attributtes))
      else
        @resource.send("build_#{resource_relation}", relation_attributtes)
      end
    end

    def parent_resource_attachment_validations
      @relation.valid?

      if @relation.errors.key? :attachment
        errors.add(:attachment, @relation.errors.full_messages_for(:attachment))
      end
    end

    def build_has_one_relation(reflection)
      owner_name = reflection.options[:as]
      return @resource.send("build_#{resource_relation}", relation_attributtes) if owner_name.blank?

      reflection.klass.new(relation_attributtes.merge(owner_name => @resource))
    end

    def relation_attributtes
      {
        attachment: @attachment,
        cached_attachment: @cached_attachment,
        user: @user
      }
    end
end
