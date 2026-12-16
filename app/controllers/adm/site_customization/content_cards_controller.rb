module Adm
  module SiteCustomization
    class ContentCardsController < Adm::BaseController
      include Translatable

      def edit
        authorize [:adm, Setting], :update?
        @content_card = ::SiteCustomization::ContentCard.find(params[:id])
        @content_card_settings = ::SiteCustomization::ContentCard::DEFAULT_SETTINGS[@content_card.kind]
        @items = orderable_items.to_a if @content_card.item_order_supported?
        @moved_item_id = params[:moved].to_i
        @moved_direction = params[:direction]

        @breadcrumbs = parent_breadcrumbs + [{ name: @content_card.title }]
        @back_button_url = redirect_path
      end

      def update
        authorize [:adm, Setting], :update?

        @content_card = ::SiteCustomization::ContentCard.find(params[:id])
        @content_card.update(content_card_params) #rubocop:disable Rails/SaveBang

        redirect_to redirect_path, notice: t(".notice")
      end

      def toggle_active
        authorize [:adm, Setting], :update?

        @content_card = ::SiteCustomization::ContentCard.find(params[:id])
        @content_card.update(active: !@content_card.active) #rubocop:disable Rails/SaveBang
      end

      def reorder
        authorize [:adm, Setting], :update?

        ordered_ids = params[:tree].map { |item| item[:id] }
        ::SiteCustomization::ContentCard.order_content_cards(ordered_ids)
        head :ok
      end

      # The order of the entries inside one tile, sent by the drag and drop list.
      def reorder_items
        authorize [:adm, Setting], :update?

        @content_card = ::SiteCustomization::ContentCard.find(params[:id])
        return head :unprocessable_entity if !@content_card.item_order_supported?

        @content_card.update!(item_order: Array(params[:tree]).map { |item| item[:id] })
        head :ok
      end

      def move_item_up
        move_item(-1)
      end

      def move_item_down
        move_item(1)
      end

      def reset_item_order
        authorize [:adm, Setting], :update?

        @content_card = ::SiteCustomization::ContentCard.find(params[:id])
        @content_card.update!(item_order: [])

        redirect_to item_order_path, notice: t(".notice")
      end

      private

        # The keyboard way of the drag and drop list: one entry swaps places with its neighbour.
        # The whole order shown is stored, so the first move turns the tile's own order into a
        # manual one.
        def move_item(offset)
          authorize [:adm, Setting], :update?

          @content_card = ::SiteCustomization::ContentCard.find(params[:id])
          return redirect_to(item_order_path) if !@content_card.item_order_supported?

          item_ids = orderable_items.to_a.map(&:id)
          index = item_ids.index(params[:item_id].to_i)
          target = index + offset if index

          if target&.between?(0, item_ids.size - 1)
            item_ids[index], item_ids[target] = item_ids[target], item_ids[index]
            @content_card.update!(item_order: item_ids)
          end

          redirect_to item_order_path(moved: params[:item_id], direction: offset.negative? ? "up" : "down")
        end

        # As a visitor sees the tile: an admin would also be shown projects that are switched off
        # or restricted to a group, and the list has to say which entries visitors get to see.
        def orderable_items
          ContentCard::Items.new(@content_card, custom_page: @content_card.landing_page)
        end

        def item_order_path(**query)
          edit_adm_site_customization_content_card_path(@content_card, anchor: "item-order", **query)
        end

        def content_card_params
          params.require(:site_customization_content_card).permit(
           :active, :title,
           *::SiteCustomization::ContentCard::DEFAULT_SETTINGS.map { |_k, v| v.keys }.flatten.uniq,
           translation_params(::SiteCustomization::ContentCard)
          )
        end

        def landing_page
          @landing_page ||= @content_card.landing_page
        end

        def adm_menu_component
          @content_card&.landing_page.present? ? Adm::LandingPages::MenuComponent.new : super
        end

        def redirect_path
          if landing_page.present?
            edit_adm_landing_pages_landing_page_path(landing_page)
          else
            adm_homepage_path(anchor: "content-cards-table")
          end
        end

        def parent_breadcrumbs
          if landing_page.present?
            [
              { name: t("adm.landing_pages.title"), icon: "web", url: adm_landing_pages_root_path },
              { name: landing_page.title, url: edit_adm_landing_pages_landing_page_path(landing_page) }
            ]
          else
            [
              { name: t("adm.menu.items.application"), icon: "desktop_windows" },
              { name: t("adm.menu.items.application_subitems.homepage"), url: adm_homepage_path }
            ]
          end
        end
    end
  end
end
