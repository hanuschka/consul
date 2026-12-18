module Adm
  class NewslettersController < Adm::BaseController
    include ImageAttributes

    def index
      authorize [:adm, :newsletter]
      @pagy, @newsletters = pagy(
        policy_scope([:adm, Newsletter])
          .includes(recipient_group: { projekt: { page: :translations } })
          .order(created_at: :desc)
      )

      @breadcrumbs = [
        { name: t("adm.menu.items.notifications"), icon: "send" },
        { name: t("adm.menu.items.notifications_subitems.newsletters") }
      ]
    end

    def show
      @newsletter = Newsletter.find(params[:id])
      authorize [:adm, @newsletter]
      @recipients_count = @newsletter.list_of_recipient_emails&.count || 0

      @breadcrumbs = [
        { name: t("adm.menu.items.notifications"), icon: "send" },
        { name: t("adm.menu.items.notifications_subitems.newsletters"), url: adm_newsletters_path },
        { name: @newsletter.subject }
      ]
    end

    def new
      @newsletter = Newsletter.new
      authorize [:adm, @newsletter]

      @projekt = Projekt.find(params[:projekt_id]) if params[:projekt_id]
      prefill_newsletter_from_projekt if @projekt.present?

      @breadcrumbs = [
        { name: t("adm.menu.items.notifications"), icon: "send" },
        { name: t("adm.menu.items.notifications_subitems.newsletters"), url: adm_newsletters_path },
        { name: t(".title") }
      ]
    end

    def create
      @newsletter = Newsletter.new(newsletter_params)
      authorize [:adm, @newsletter]

      if @newsletter.save
        redirect_to edit_adm_newsletter_path(@newsletter), notice: t(".success")
      else
        @breadcrumbs = [
          { name: t("adm.menu.items.notifications"), icon: "send" },
          { name: t("adm.menu.items.notifications_subitems.newsletters"), url: adm_newsletters_path },
          { name: t("adm.newsletters.new.title") }
        ]
        render :new, status: :unprocessable_entity
      end
    end

    def edit
      @newsletter = Newsletter.find(params[:id])
      authorize [:adm, @newsletter]
      @newsletter_image = @newsletter.image
      unless @newsletter_image
        @newsletter_image = @newsletter.build_image(user: current_user)
        @newsletter_image.save!(validate: false)
      end

      if @newsletter.draft?
        ::Newsletters::MigrateBodyToContentBlocks.call(@newsletter)
      end

      @content_blocks = @newsletter.content_blocks

      @breadcrumbs = [
        { name: t("adm.menu.items.notifications"), icon: "send" },
        { name: t("adm.menu.items.notifications_subitems.newsletters"), url: adm_newsletters_path },
        { name: @newsletter.subject }
      ]
    end

    def update
      @newsletter = Newsletter.find(params[:id])
      authorize [:adm, @newsletter]

      if @newsletter.update(newsletter_params)
        redirect_to adm_newsletter_path(@newsletter), notice: t(".success")
      else
        @breadcrumbs = [
          { name: t("adm.menu.items.notifications"), icon: "send" },
          { name: t("adm.menu.items.notifications_subitems.newsletters"), url: adm_newsletters_path },
          { name: t("adm.newsletters.edit.title") }
        ]
        render :edit, status: :unprocessable_entity
      end
    end

    def destroy
      @newsletter = Newsletter.find(params[:id])
      authorize [:adm, @newsletter]

      @newsletter.destroy!
      redirect_to adm_newsletters_path, notice: t(".success")
    end

    def deliver
      @newsletter = Newsletter.find(params[:id])
      authorize [:adm, @newsletter]

      if @newsletter.draft? && @newsletter.content_blocks.none? && @newsletter.body.blank?
        redirect_to adm_newsletter_path(@newsletter), alert: t("adm.newsletters.show.deliver_no_content")

        return
      end

      @newsletter.snapshot_content_blocks_to_body!

      if @newsletter.valid?
        @newsletter.delay.deliver
        @newsletter.update!(sent_at: Time.current)
        redirect_to adm_newsletter_path(@newsletter), notice: t("adm.newsletters.show.deliver_success")
      else
        redirect_to adm_newsletter_path(@newsletter), alert: t("admin.segment_recipient.invalid_recipients_segment")
      end
    end

    def send_test
      @newsletter = Newsletter.find(params[:id])
      authorize [:adm, @newsletter]

      Mailer.newsletter(@newsletter, current_user.email).deliver_now
      redirect_to adm_newsletter_path(@newsletter), notice: t("adm.newsletters.show.send_test_success")
    end

    def settings
      authorize [:adm, :newsletter]

      @breadcrumbs = [
        { name: t("adm.menu.items.notifications"), icon: "send" },
        { name: t("adm.menu.items.notifications_subitems.newsletters"), url: adm_newsletters_path },
        { name: t("adm.newsletters.settings.title") }
      ]
    end

    private

      def newsletter_params
        params.require(:newsletter).permit(
          :subject, :recipient_group_id, :from, :body, :title, :subtitle,
          :greeting, :title_color, :subtitle_color, :respect_newsletter_optout,
          image_attributes: image_attributes
        )
      end

      def prefill_newsletter_from_projekt
        @newsletter.subject = t("custom.newsletters.new_projekt.subject", title: @projekt.title)
        @newsletter.from = Setting["mailer_from_address"]
        @newsletter.segment_recipient = "newsletter_subscribers"
        @newsletter.recipient_group = default_recipient_group_for_prefill
        @newsletter.body = newsletter_body
      end

      def default_recipient_group_for_prefill
        RecipientGroup.find_by(access_method: "all_newsletter_subscriber_ids") ||
          RecipientGroup.order(:id).first
      end

      def newsletter_body
        component = ::Newsletters::ProjektBlockComponent.new(
          projekt: @projekt,
          intro: t("custom.newsletters.new_projekt.intro")
        )

        view_context.render(component)
      end
  end
end
