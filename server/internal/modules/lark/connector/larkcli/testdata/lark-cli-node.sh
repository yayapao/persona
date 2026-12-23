#!/bin/sh
case "$*" in
  "--version"|"--profile work --version"|"--profile second --version"|"--profile absent --version")
    printf 'lark-cli version %s\n' "${FAKE_VERSION:-1.0.101}" ;;
  "profile list")
    printf '%s\n' '[{"name":"work","appId":"synthetic-app","token":"synthetic-private-field"},{"name":"second"}]' ;;
  "--profile work auth status --json"|"--profile second auth status --json")
    printf '{"identities":{"user":{"status":"%s","openId":"ou_synthetic","scope":"%s"}}}\n' "${FAKE_LOGIN:-ready}" "${FAKE_SCOPE:-im:chat:read im:message:readonly im:message.group_msg:get_as_user}" ;;
  "--profile work im +chat-list --types group --sort active_time --page-size 50 --as user --format json")
    printf '%s\n' '{"data":{"chats":[{"chat_id":"oc_alpha","chat_mode":"group","name":"Alpha","description":"synthetic-private-field"},{"chat_id":"oc_dm","chat_mode":"p2p"},{"chat_id":"oc_unknown"}]}}' ;;
  "--profile work im +chat-list --types p2p,group --sort active_time --page-size 30 --as user --format json")
    printf '%s\n' '{"data":{"chats":[{"chat_id":"oc_dm","chat_mode":"p2p","name":"Legacy"}]}}' ;;
  "--profile work im chats get --chat-id oc_dm --as user --format json")
    printf '%s\n' '{"data":{"chat_mode":"p2p"}}' ;;
  "--profile work im chats get --chat-id oc_alpha --as user --format json")
    printf '%s\n' '{"data":{"chat_mode":"group","name":"Alpha"}}' ;;
  "--profile work im +chat-messages-list --chat-id oc_alpha --order desc --page-size 2 --no-reactions --as user --format json")
    printf '%s\n' '{
      "ok": true,
      "identity": "user",
      "data": {
        "messages": [
          {
            "message_id": "om_shortcut_post",
            "chat_id": "oc_alpha",
            "msg_type": "post",
            "content": "Example title\nFirst paragraph\nSecond paragraph",
            "create_time": "2030-01-01 12:01",
            "sender": {"id": "ou_example_named", "id_type": "open_id", "sender_type": "user", "name": "Example Peer"},
            "deleted": false,
            "updated": false
          },
          {
            "message_id": "om_shortcut_text",
            "chat_id": "oc_alpha",
            "msg_type": "text",
            "content": "Example text",
            "create_time": "2030-01-01 12:00",
            "sender": {"id": "ou_example_unnamed", "id_type": "open_id", "sender_type": "user"},
            "deleted": false,
            "updated": false
          }
        ],
        "total": 2,
        "has_more": true,
        "page_token": "legacy_cursor"
      }
    }' ;;
  '--profile work api GET /open-apis/im/v1/messages --params {"container_id":"oc_alpha","container_id_type":"chat","page_size":2,"sort_type":"ByCreateTimeDesc","with_sender_name":"true"} --as user --format json')
    case "$FAKE_MESSAGE" in
      wrong_chat)
        printf '%s\n' '{"data":{"items":[{"chat_id":"oc_other","message_id":"om_wrong","body":{"content":"cross-chat body"}}]}}' ;;
      forbidden)
        printf '%s\n' '{"ok":false,"error":{"type":"permission","missing_scopes":["im:message.group_msg:get_as_user","synthetic-private-field"]}}' >&2
        exit 1 ;;
      *)
        printf '%s\n' '{"ok":true,"data":{"items":[{"chat_id":"oc_alpha","message_id":"om_2","msg_type":"post","create_time":"1893499200123","sender_name":"Top Level Name","sender":{"id":"ou_synthetic","id_type":"open_id","sender_type":"user","sender_name":"Synthetic Sender","name":"Compatibility Name","tenant_key":"synthetic-private-field"},"body":{"content":"{\"title\":\"Example title\",\"content\":[[{\"tag\":\"text\",\"text\":\"First line \"},{\"tag\":\"a\",\"text\":\"linked label\",\"href\":\"https://example.com/synthetic-private-field\"}],[{\"tag\":\"img\",\"image_key\":\"synthetic-private-field\"},{\"tag\":\"text\",\"text\":\"Second line\"}]]}"}},{"chat_id":"oc_alpha","message_id":"om_1","msg_type":"image","create_time":"1893499140000","sender":{"id":"ou_example_peer","id_type":"open_id","sender_name":""},"body":{"content":"{\"image_key\":\"synthetic-private-field\"}"}}],"has_more":true,"page_token":"synthetic-provider-cursor"}}' ;;
    esac ;;
  '--profile work api GET /open-apis/im/v1/messages --params {"container_id":"oc_alpha","container_id_type":"chat","page_size":2,"page_token":"synthetic-provider-cursor","sort_type":"ByCreateTimeDesc","with_sender_name":"true"} --as user --format json')
    printf '%s\n' '{"data":{"items":[{"chat_id":"oc_alpha","message_id":"om_0","msg_type":"text","create_time":"1893499080000","sender":{"id":"ou_example_peer","id_type":"open_id","name":"Example Peer"},"body":{"content":"{\"text\":\"Older\"}"}}]}}' ;;
  '--profile work api GET /open-apis/im/v1/messages --params {"container_id":"oc_alpha","container_id_type":"chat","page_size":4,"sort_type":"ByCreateTimeDesc","with_sender_name":"true"} --as user --format json')
    printf '%s\n' '{"data":{"items":[
      {"chat_id":"oc_alpha","message_id":"om_card","msg_type":"interactive","create_time":"1893499200123","sender":{"id":"ou_example_peer"},"body":{"content":"{\"title\":null,\"elements\":[[{\"tag\":\"text\",\"text\":\"Example card\"},{\"tag\":\"button\",\"text\":\"synthetic-private-field\",\"value\":\"synthetic-private-field\"}],[{\"tag\":\"image\",\"image_key\":\"synthetic-private-field\"}]]}"}},
      {"chat_id":"oc_alpha","message_id":"om_event","msg_type":"system","create_time":"1893499140000","sender":{"id":""},"body":{"content":"{\"template\":\"{from_user} invited {to_chatters}.\",\"from_user\":[\"Example inviter\"],\"to_chatters\":[\"Example member\",\"ou_synthetic-private-field\"],\"divider_text\":{}}"}},
      {"chat_id":"oc_alpha","message_id":"om_group_event","msg_type":"system","create_time":"1893499080000","sender":{"id":""},"body":{"content":"{\"template\":\"The group name changed from {old_group_name} to {group_name}.\",\"from_user\":[],\"to_chatters\":[],\"divider_text\":{}}"}},
      {"chat_id":"oc_alpha","message_id":"om_attachment","msg_type":"file","create_time":"1893499020000","sender":{"id":"ou_example_peer"},"body":{"content":"{\"file_key\":\"synthetic-private-field\"}"}}
    ]}}' ;;
  *) exit 27 ;;
esac
