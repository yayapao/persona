package cachemonitor

import (
	"encoding/json"
	"strings"
)

func resource(name string) []byte {
	data, err := resources.ReadFile(name)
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

func language(locale string) string { return "zh-Hans" }

type labels map[string]string

func (words labels) format(key string, pairs ...string) string {
	return strings.NewReplacer(pairs...).Replace(words[key])
}
