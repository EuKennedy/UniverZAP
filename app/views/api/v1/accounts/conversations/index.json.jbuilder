json.data do
  json.meta do
    json.mine_count @conversations_count[:mine_count]
    json.assigned_count @conversations_count[:assigned_count]
    json.unassigned_count @conversations_count[:unassigned_count]
    json.all_count @conversations_count[:all_count]
    json.all_status_count @conversations_count[:all_status_count]
    json.waiting_count @conversations_count[:waiting_count]
    json.in_attendance_count @conversations_count[:in_attendance_count]
    json.awaiting_customer_count @conversations_count[:awaiting_customer_count]
    json.group_count @conversations_count[:group_count]
    json.status_count @conversations_count[:status_count]
    json.team_count @conversations_count[:team_count]
    json.resolved_count @conversations_count[:resolved_count]
    json.scheduled_count @conversations_count[:scheduled_count]
  end
  json.payload do
    json.array! @conversations do |conversation|
      json.partial! 'api/v1/conversations/partials/conversation', formats: [:json], conversation: conversation
    end
  end
end
