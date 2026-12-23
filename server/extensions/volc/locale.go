package volc

import (
	"embed"
	"encoding/json"
	"fmt"
	"strings"
)

//go:embed manifest.json
var Manifest []byte

//go:embed locales
var resources embed.FS

func resource(path string) []byte {
	data, err := resources.ReadFile(path)
	if err != nil {
		panic(err)
	}
	return data
}

var Locales = map[string][]byte{
	"zh-Hans": resource("locales/zh-Hans.json"),
}

var messages = func() map[string]map[string]string {
	result := make(map[string]map[string]string)
	for lang := range Locales {
		var labels map[string]string
		if err := json.Unmarshal(resource("locales/messages/"+lang+".json"), &labels); err != nil {
			panic(err)
		}
		result[lang] = labels
	}
	return result
}()

func language(tag, fallback string) string { return "zh-Hans" }

type arguments map[string]any

func message(lang, key string, args ...arguments) string {
	text := messages[lang][key]
	for _, fields := range args {
		for name, value := range fields {
			text = strings.ReplaceAll(text, "{"+name+"}", fmt.Sprint(value))
		}
	}
	return text
}
