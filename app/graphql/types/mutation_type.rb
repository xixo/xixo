# frozen_string_literal: true

module Types
  class MutationType < Types::BaseObject
    field :add_note, mutation: Mutations::AddNote, grants: "xixo:catalog:write"
    field :ask_catalog, mutation: Mutations::AskCatalog, grants: "xixo:catalog:write"
    field :snapshot_url, mutation: Mutations::SnapshotUrl, grants: "xixo:catalog:write"
    field :fetch_url, mutation: Mutations::FetchUrl, grants: "xixo:catalog:write"

    field :analyze_feed, mutation: Mutations::AnalyzeFeed, grants: "xixo:catalog:write"
    field :rename_feed, mutation: Mutations::RenameFeed, grants: "xixo:catalog:write"
    field :note_feed, mutation: Mutations::NoteFeed, grants: "xixo:catalog:write"
    field :set_feed_timeout, mutation: Mutations::SetFeedTimeout, grants: "xixo:catalog:write"
    field :set_feed_lifetime, mutation: Mutations::SetFeedLifetime, grants: "xixo:catalog:write"
    field :forget_feed, mutation: Mutations::ForgetFeed, grants: "xixo:catalog:write"
    field :connect_feeds, mutation: Mutations::ConnectFeeds, grants: "xixo:catalog:write"
    field :split_reference, mutation: Mutations::SplitReference, grants: "xixo:catalog:write"

    field :attach_resource, mutation: Mutations::AttachResource, grants: "xixo:resources:command"
    field :approve_link_request, mutation: Mutations::ApproveLinkRequest, grants: "xixo:resources:command"
    field :deny_link_request, mutation: Mutations::DenyLinkRequest, grants: "xixo:resources:command"
    field :set_machine_plan, mutation: Mutations::SetMachinePlan, grants: "xixo:resources:command"
    field :set_folder_for_everyone, mutation: Mutations::SetFolderForEveryone, grants: "xixo:resources:command"
    field :set_folder_writable, mutation: Mutations::SetFolderWritable, grants: "xixo:resources:command"
    field :request_machine_update, mutation: Mutations::RequestMachineUpdate, grants: "xixo:settings:write"
    field :update_resource, mutation: Mutations::UpdateResource, grants: "xixo:resources:command"
    field :archive_resource, mutation: Mutations::ArchiveResource, grants: "xixo:resources:command"
    field :delete_resource, mutation: Mutations::DeleteResource, grants: "xixo:resources:command"
    field :sync_resource, mutation: Mutations::SyncResource, grants: "xixo:resources:command"
    field :check_resource, mutation: Mutations::CheckResource, grants: "xixo:resources:command"
    field :set_default_storage, mutation: Mutations::SetDefaultStorage, grants: "xixo:resources:command"
    field :set_default_inference, mutation: Mutations::SetDefaultInference, grants: "xixo:resources:command"
    field :set_default_large_files, mutation: Mutations::SetDefaultLargeFiles, grants: "xixo:resources:command"
    field :set_sync_interval, mutation: Mutations::SetSyncInterval, grants: "xixo:resources:command"

    field :set_setting, mutation: Mutations::SetSetting, grants: "xixo:settings:write"
    field :request_server_update, mutation: Mutations::RequestServerUpdate, grants: "xixo:settings:write"

    field :export_feeds, mutation: Mutations::ExportFeeds, grants: "xixo:catalog:write"
    field :move_files, mutation: Mutations::MoveFiles, grants: "xixo:resources:command"
    field :decide_proposal, mutation: Mutations::DecideProposal, grants: "xixo:resources:command"
    field :undo_proposal, mutation: Mutations::UndoProposal, grants: "xixo:resources:command"
    field :save_organizer, mutation: Mutations::SaveOrganizer, grants: "xixo:resources:command"
    field :remove_organizer, mutation: Mutations::RemoveOrganizer, grants: "xixo:resources:command"
    field :cancel_run, mutation: Mutations::CancelRun, grants: "xixo:catalog:write"
    field :cancel_analysis, mutation: Mutations::CancelAnalysis, grants: "xixo:catalog:write"
    field :tag_feeds, mutation: Mutations::TagFeeds, grants: "xixo:catalog:write"
    field :save_feed, mutation: Mutations::SaveFeed, grants: "xixo:catalog:write"
    field :run_feed, mutation: Mutations::RunFeed, grants: "xixo:catalog:write"
    field :pause_feed, mutation: Mutations::PauseFeed, grants: "xixo:catalog:write"
    field :delete_feed, mutation: Mutations::DeleteFeed, grants: "xixo:catalog:write"
  end
end
