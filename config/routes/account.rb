resource :account, controller: "account", only: [:show, :update, :delete] do
  get :erase, on: :collection
  get :refresh_activities, on: :collection
  patch :update_username, on: :member
  get :edit_details, on: :member
  patch :update_details, on: :member
  get :missing_data, on: :member
  patch :update_missing_data, on: :member
end

resource :subscriptions, only: [:edit, :update] do
  delete :cancel_projekts, on: :collection
  patch "projekts/:projekt_id", action: :update_projekt, as: :update_projekt, on: :collection
end
