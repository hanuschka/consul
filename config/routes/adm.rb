namespace :adm do
  root to: "home#show"

  patch "attribute/:record_type/:id", to: "attribute#update", as: :attribute

  # application
  resource :homepage, controller: "homepage", only: [:show]
  resource :navbar, controller: "navbar", only: [:show]
  resources :navbar_items, only: [:new, :create, :edit, :update, :destroy] do
    patch :reorder, on: :collection
  end
  resource :overview_pages, only: [], controller: "overview_pages" do
    get :projekt
    get :others
  end

  resources :settings, only: [] do
    get :metadata, on: :collection
    get :gdpr, on: :collection
    get :registration, on: :collection
    get :file_settings, on: :collection
  end
  resource :features, controller: "features", only: [:show]
  resource :brevo_member_sync, controller: "brevo_member_sync", only: [:show, :create]
  get "brevo_member_sync/logs/:id", to: "brevo_member_sync#log", as: :brevo_member_sync_log
  resource :whatsapp, controller: "whatsapp", only: [:show] do
    # One page per tab rather than one page with seven panels: each loads only
    # its own data, and the two 360dialog round-trips now cost only the pages
    # that actually show their answer.
    get :connection
    get :settings
    get :templates
    get :qr_code
    get :reach
    get :test_message

    # Named apart from the GET page above, which owns `test_message`.
    post :send_test_message
    post :register_webhook
    post :create_template
    patch :use_template
    post :create_notification_template
    patch :use_notification_template
    post :resubmit_notification_template
    delete :delete_template
    # PDF QR poster disabled for now — see Adm::WhatsappController.
    # get :qr_poster
  end
  resources :registered_addresses, only: [:index]
  resources :registered_address_streets, only: [] do
    get :search, on: :collection
  end
  resource :default_map_location, controller: "default_map_location", only: [:show, :update]
  resource :system_user, controller: "system_user", only: [:edit, :update]
  resources :map_locations, only: [] do
    post :update_screenshot, on: :member
  end
  resources :map_layers, only: [:new, :create, :edit, :update, :destroy]
  resources :saved_content_blocks, only: [:create, :update, :destroy]
  resources :tags, only: [:index, :new, :create, :edit, :update, :destroy]
  resources :individual_groups, only: [:index, :show, :new, :create, :edit, :update, :destroy] do
    resources :individual_group_values, as: :values, only: [:show, :new, :create, :edit, :update, :destroy] do
      post :search_user, on: :member
      post :add_user, on: :member
      post :add_email, on: :member
      post :add_from_csv, on: :member
      delete :remove_user, on: :member
      delete :remove_email_from_auto_join_emails, on: :member
    end
  end
  resources :age_ranges, only: [:index, :new, :create, :edit, :update, :destroy] do
    patch :reorder, on: :collection
  end
  resources :sdg_goals, only: [:index, :new, :create, :edit, :update, :destroy] do
    patch :reorder, on: :collection
  end
  # application

  # profiles
  resource :role_assignment, only: [] do
    post :create
    delete :destroy
    post :create_pending
    delete :destroy_pending
  end

  resources :administrators, only: [:index, :new, :destroy] do
    post :search, on: :collection
  end
  resources :moderators, only: [:index, :new, :destroy] do
    post :search, on: :collection
  end
  resources :valuators, only: [:index, :new, :destroy] do
    post :search, on: :collection
  end
  resources :officing_managers, only: [:index, :new, :destroy] do
    post :search, on: :collection
  end
  resources :users, only: [:index, :edit, :update, :destroy] do
    patch :verify, on: :member
    patch :unverify, on: :member
    get :audits, on: :member
    get :csv_download, on: :collection
  end
  # profiles

  # notifications
  resources :modal_notifications, except: :show

  scope :newsletters do
    resources :recipient_groups, except: [:show, :new] do
      resources :filters,
                controller: "recipient_group_filters",
                only: [:create, :update, :destroy] do
        collection do
          post :reorder
          get :recount
        end
      end
    end
    resources :unregistered_newsletter_subscribers, only: [:index, :destroy]
  end
  resources :newsletters do
    member do
      post :deliver
      post :send_test
    end
    collection do
      get :settings
    end
    resources :content_blocks,
              controller: "newsletters/content_blocks",
              only: [:create, :update, :destroy] do
      member do
        patch :update_position
        patch :change_with_ai
        get :ai_generation_status
        delete :cancel_ai_generation
      end
      collection do
        post :generate_with_ai
      end
    end
  end
  resources :newsletter_projekt_blocks, only: [:show], controller: "newsletters/projekt_blocks"
  # notifications

  resources :email_templates, only: [:update] do
    post :send_test, on: :member
  end
  resources :global_email_templates, only: [:index]

  resource :statistics, controller: "statistics", only: [:show]
  resource :matomo, controller: "matomo", only: [:show]
  get "help(/:adm_section)", to: "help#show", as: :help,
      constraints: { adm_section: /#{Adm::Section::NAMES.join("|")}/ }
  resource :apps, controller: "apps", only: [:show]

  # The Mitmachbox instance page (administrators only): one controller per tab
  # in Adm::MitmachboxInstance, each loading only its own platform data.
  get "mitmachbox", to: "mitmachbox_instance/overview#show", as: :mitmachbox
  scope "mitmachbox", module: "mitmachbox_instance", as: :mitmachbox do
    get "alerts", to: "alerts#show", as: :alerts
    patch "notifications", to: "notifications#update", as: :notifications
    get "boxes", to: "boxes#show", as: :boxes
    get "boxes/order", to: "boxes#new_order", as: :box_order
    post "boxes/requests", to: "boxes#create_request", as: :box_requests
    scope "boxes/:assignment_id", constraints: { assignment_id: /\d+/ }, format: false do
      get "extension", to: "boxes#new_extension", as: :box_extension
      scope "return-label" do
        get "/", to: "boxes#new_return_label", as: :new_return_label
        post "/", to: "boxes#create_return_label", as: :return_label
        get "label.pdf", to: "boxes#return_label_pdf", as: :return_label_pdf
        get "qr.png", to: "boxes#return_label_qr", as: :return_label_qr
      end
    end
    get "print-orders", to: "print_orders#show", as: :print_orders
    get "dauertafel", to: "dauertafel#show", as: :dauertafel
    patch "dauertafel", to: "dauertafel#update"
    scope "dauertafel", as: :dauertafel, format: false do
      post "upload", to: "dauertafel#upload", as: :upload
      delete "upload", to: "dauertafel#delete_upload"
      post "assets", to: "dauertafel#upload_asset", as: :assets
      delete "assets/:id", to: "dauertafel#delete_asset", as: :asset, constraints: { id: /\d+/ }
      get "platte.pdf", to: "dauertafel#plate_pdf", as: :plate_pdf
      get "vorlage.pdf", to: "dauertafel#template_pdf", as: :template_pdf
      get "platte.png", to: "dauertafel#preview", as: :preview
      get "style-previews/:style", to: "dauertafel#style_preview", as: :style_preview,
                                   constraints: { style: /[a-z_]+/ }
    end
  end
  resource :connection, controller: "connection", only: [:show]
  get "connect", to: "connection#show"

  resources :ai_settings, only: [:index, :update] do
    patch :update_api_key, on: :collection
  end
  resources :external_api_keys, only: [:index, :show, :edit, :update]
  resources :machine_translations, only: [:index, :destroy]
  resources :api_clients, only: [:index, :show, :new, :create, :edit, :update, :destroy] do
    post :regenerate_token, on: :member
    get :logs, on: :member
    resource :service_user, only: [:edit, :update], controller: "api_clients/service_users"
  end
  resources :api_request_logs, only: [:index, :show] do
    delete :destroy_all, on: :collection
  end

  namespace :site_customization do
    resources :pages, only: [:index, :edit, :update] do
      patch :toggle_status, on: :member
      patch :reorder, on: :collection
    end

    resources :content_cards, only: [:edit, :update] do
      patch :toggle_active, on: :member
      patch :reorder, on: :collection
      patch :reorder_items, on: :member
      patch :move_item_up, on: :member
      patch :move_item_down, on: :member
      patch :reset_item_order, on: :member
    end
  end

  resources :masterportal_imports, only: [:create] do
    collection do
      get :collections
      get :status
    end
  end

  # Redirects from the former projekts/overview_page and projekts/overviews routes
  get "projekts/overview_page/navigation", to: redirect("/adm/overview_pages/projekt")
  get "projekts/overview_page/footer",     to: redirect("/adm/overview_pages/projekt")
  get "projekts/overviews",                to: redirect("/adm/overview_pages/others")

  # The cross-instance import lost its own tab and became one of the three
  # sources behind "Projekt importieren"; bookmarks of the old screen land on
  # the source that replaced it.
  get "projekts/instance_import",     to: redirect("/adm/projekts/imports/from_consul_projekt/new")
  get "projekts/instance_import/new", to: redirect("/adm/projekts/imports/from_consul_projekt/new")
end
