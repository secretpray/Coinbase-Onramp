# frozen_string_literal: true

Rails.application.routes.draw do
  devise_for :users, controllers: { omniauth_callbacks: "users/omniauth_callbacks" }

  root "dashboard#index"

  get "locale/:locale", to: "locales#switch", as: :switch_locale

  resource :profile, only: %i[show update]
  resource :account, only: %i[edit update]

  get  "onramp", to: "onramp#new", as: :new_onramp
  post "onramp", to: "onramp#create", as: :onramp
  post "onramp/quote", to: "onramp#quote", as: :onramp_quote
  post "onramp/faucet", to: "onramp#faucet", as: :onramp_faucet
  get  "onramp/return", to: "onramp#return", as: :onramp_return
  get  "onramp/return/status", to: "onramp#return_status", as: :onramp_return_status

  resources :transactions, only: %i[index show] do
    post :sync, on: :collection
  end

  resource :stats, only: %i[show]

  namespace :webhooks do
    post "coinbase", to: "coinbase#create"
  end

  namespace :admin do
    resources :api_logs, only: %i[index show]
    resources :webhook_events, only: %i[index show] do
      post :reprocess, on: :member
    end
    resource :webhook_simulator, only: %i[new create]
    resource :stats, only: %i[show] do
      post :sync, on: :collection
    end
  end

  get "up" => "rails/health#show", as: :rails_health_check

  get "manifest" => "rails/pwa#manifest", as: :pwa_manifest
  get "service-worker" => "rails/pwa#service_worker", as: :pwa_service_worker
end
