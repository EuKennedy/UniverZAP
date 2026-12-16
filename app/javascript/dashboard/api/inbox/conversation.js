/* global axios */
import ApiClient from '../ApiClient';

class ConversationApi extends ApiClient {
  constructor() {
    super('conversations', { accountScoped: true });
  }

  get({
    inboxId,
    status,
    assigneeType,
    page,
    labels,
    teamId,
    conversationType,
    sortBy,
    updatedWithin,
    attendanceState,
    createdOn,
    assigneeId,
    unread,
  }) {
    return axios.get(this.url, {
      params: {
        assignee_id: assigneeId,
        unread,
        created_on: createdOn,
        timezone: createdOn
          ? Intl.DateTimeFormat().resolvedOptions().timeZone
          : undefined,
        inbox_id: inboxId,
        team_id: teamId,
        status,
        assignee_type: assigneeType,
        page,
        labels,
        conversation_type: conversationType,
        sort_by: sortBy,
        updated_within: updatedWithin,
        attendance_state: attendanceState,
      },
    });
  }

  // UniverZAP: date conditions are compared in the agent's timezone.
  filter(payload) {
    return axios.post(`${this.url}/filter`, payload.queryData, {
      params: {
        page: payload.page,
        timezone: Intl.DateTimeFormat().resolvedOptions().timeZone,
      },
    });
  }

  // UniverZAP: conversations started per day ({ 'YYYY-MM-DD': count }) for the
  // agenda strip, scoped like the list itself.
  createdPerDay({
    from,
    to,
    inboxId,
    status,
    assigneeType,
    labels,
    teamId,
    conversationType,
    attendanceState,
  }) {
    return axios.get(`${this.url}/created_per_day`, {
      params: {
        from,
        to,
        timezone: Intl.DateTimeFormat().resolvedOptions().timeZone,
        inbox_id: inboxId,
        team_id: teamId,
        status,
        assignee_type: assigneeType,
        labels,
        conversation_type: conversationType,
        attendance_state: attendanceState,
      },
    });
  }

  search({ q }) {
    return axios.get(`${this.url}/search`, {
      params: {
        q,
        page: 1,
      },
    });
  }

  toggleStatus({
    conversationId,
    status,
    snoozedUntil = null,
    closingLabel = null,
  }) {
    return axios.post(`${this.url}/${conversationId}/toggle_status`, {
      status,
      snoozed_until: snoozedUntil,
      ...(closingLabel ? { closing_label: closingLabel } : {}),
    });
  }

  togglePriority({ conversationId, priority }) {
    return axios.post(`${this.url}/${conversationId}/toggle_priority`, {
      priority,
    });
  }

  togglePin({ conversationId }) {
    return axios.post(`${this.url}/${conversationId}/toggle_pin`);
  }

  assignAgent({ conversationId, agentId }) {
    return axios.post(`${this.url}/${conversationId}/assignments`, {
      assignee_id: agentId,
    });
  }

  assignTeam({ conversationId, teamId }) {
    const params = { team_id: teamId };
    return axios.post(`${this.url}/${conversationId}/assignments`, params);
  }

  markMessageRead({ id }) {
    return axios.post(`${this.url}/${id}/update_last_seen`);
  }

  markMessagesUnread({ id }) {
    return axios.post(`${this.url}/${id}/unread`);
  }

  toggleTyping({ conversationId, status, isPrivate }) {
    return axios.post(`${this.url}/${conversationId}/toggle_typing_status`, {
      typing_status: status,
      is_private: isPrivate,
    });
  }

  mute(conversationId) {
    return axios.post(`${this.url}/${conversationId}/mute`);
  }

  unmute(conversationId) {
    return axios.post(`${this.url}/${conversationId}/unmute`);
  }

  meta({ inboxId, status, assigneeType, labels, teamId, conversationType }) {
    return axios.get(`${this.url}/meta`, {
      params: {
        inbox_id: inboxId,
        status,
        assignee_type: assigneeType,
        labels,
        team_id: teamId,
        conversation_type: conversationType,
      },
    });
  }

  sendEmailTranscript({ conversationId, email }) {
    return axios.post(`${this.url}/${conversationId}/transcript`, { email });
  }

  // UniverZAP: "Agendar" from the customer sheet.
  schedule({ conversationId, attributes }) {
    return axios.post(`${this.url}/${conversationId}/schedule`, attributes);
  }

  updateCustomAttributes({ conversationId, customAttributes }) {
    return axios.post(`${this.url}/${conversationId}/custom_attributes`, {
      custom_attributes: customAttributes,
    });
  }

  fetchParticipants(conversationId) {
    return axios.get(`${this.url}/${conversationId}/participants`);
  }

  updateParticipants({ conversationId, userIds }) {
    return axios.patch(`${this.url}/${conversationId}/participants`, {
      user_ids: userIds,
    });
  }

  getAllAttachments(conversationId) {
    return axios.get(`${this.url}/${conversationId}/attachments`);
  }

  getInboxAssistant(conversationId) {
    return axios.get(`${this.url}/${conversationId}/inbox_assistant`);
  }

  attachToKanban({ conversationId, funnelStageId, title }) {
    return axios.post(`${this.url}/${conversationId}/attach_to_kanban`, {
      funnel_stage_id: funnelStageId,
      title,
    });
  }

  setAutopilot({ conversationId, aiAssistantId, enabled }) {
    return axios.post(`${this.url}/${conversationId}/autopilot`, {
      ai_assistant_id: aiAssistantId,
      enabled,
    });
  }

  delete(conversationId) {
    return axios.delete(`${this.url}/${conversationId}`);
  }
}

export default new ConversationApi();
