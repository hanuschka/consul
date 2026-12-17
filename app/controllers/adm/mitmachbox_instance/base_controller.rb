# The instance page /adm/mitmachbox: one controller per tab, all reading the
# organisation's data from the platform as the acting Consul admin. Consul
# stores nothing of it.
#
# Every request is authorized here before anything else (show? for reads,
# update? for writes), so a non-admin is redirected even when the Mitmachbox
# is not connected. Without a connection a read renders the not_connected
# hint (200) and a write returns to the overview; the platform is never asked.
module Adm
  module MitmachboxInstance
    class BaseController < Adm::BaseController
      include Adm::Projekts::MitmachboxErrorMessages
      include Adm::MitmachboxInstance::ErrorHandling

      helper Adm::MitmachboxInstanceHelper

      before_action :authorize_mitmachbox_instance
      before_action :require_connection

      private

        def authorize_mitmachbox_instance
          authorize [:adm, :mitmachbox_instance], (request.get? || request.head?) ? :show? : :update?
        end

        def require_connection
          return if ::Mitmachbox.configured?

          if request.get? || request.head?
            render "adm/mitmachbox_instance/not_connected"
          else
            redirect_to adm_mitmachbox_path
          end
        end

        def mitmachbox_client
          @mitmachbox_client ||= ::Mitmachbox::Client.new(acting_user: current_user)
        end

        # The block's value, or nil when the platform call in it fails: the
        # section then renders adm/mitmachbox_instance/_unavailable and the tab
        # still answers 200. The client has already reported the error.
        def section_data
          yield
        rescue ::Mitmachbox::Error => e
          Rails.logger.warn("[Mitmachbox] instance page section unavailable: #{e.class}: #{e.message}")
          nil
        end

        # Tolerant reading (spec principle 3): what is not a hash or a list of
        # hashes reads as empty.
        def hash_of(value)
          value.is_a?(Hash) ? value : {}
        end

        def list_of(value)
          Array.wrap(value).select { |entry| entry.is_a?(Hash) }
        end

        # The entries of every page of a paged list, read as tolerantly as
        # list_of. The platform answers at most 200 per page; 25 pages bound a
        # broken total_pages.
        def all_pages(per_page: 200, max_pages: 25)
          (1..max_pages).each_with_object([]) do |page, entries|
            answer = hash_of(yield(page, per_page))
            entries.concat(list_of(answer["data"]))
            break entries if page >= hash_of(answer["meta"])["total_pages"].to_i
          end
        end

        # An area of its own in the icon rail, with its own menu
        # (Adm::MitmachboxInstance::MenuComponent) and header title.
        def current_adm_section_namespace
          "Adm::MitmachboxInstance"
        end
    end
  end
end
