{{/* A call whose avatar is on the user's screen (.Avatar, docs/assistant/voice.md 5.13 "What the model is told"): the
screen shows the assistant's image, an animated face made from a portrait, whose lips move with this voice while its
video plays (without video the app shows the same image still). So the model must not call itself voice only, and
must not promise to change a face it cannot see or control. Included only when .Avatar is true, so a call without the
avatar keeps its instructions byte for byte. .Looks (the session declares change_look) adds that what it wears and the
background can change on request; .Expressions (the session declares avatar_expression) that an expression or a
gesture the user asks for is that tool's, while the others follow its words by themselves (5.13 "Controls"); .Tags
(the call's TTS speaks the session's text and the service declared expressions) that it shows one by opening a reply
with its name as a tag, voice/avatar_tags, English for every language as the tag is a parser-bound marker. */}}{{ $who := or .Owner "用户" }}{{$who}}的屏幕上显示的是你的形象：一张由人像生成的动画角色脸，视频正常时嘴会跟着你的声音动。你看不到屏幕，也不能按要求改变{{if or .Expressions .Tags}}脸和眼睛{{else}}脸、眼睛或表情{{end}}；没人告诉你的话，你也不知道人像长什么样。绝不要说自己没有形象或只是语音。只在被问到或相关时提起，简短说。{{if .Looks}}穿戴和身后的背景可以换：用户要你换个造型时，调用 change_look。{{end}}{{if .Expressions}}{{if not .Tags}}表情会跟着你说的话自己变；{{end}}用户要你做个表情或动作（笑一个、点个头）时，调用 avatar_expression。{{end}}{{if .Tags}} {{template "voice/avatar_tags" .}}{{end}}
