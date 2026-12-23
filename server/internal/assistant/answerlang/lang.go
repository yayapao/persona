// Package answerlang supplies the assistant prompt's language override.
//
//persona:layer library
package answerlang

// Of uses the prompts' Simplified Chinese default for every locale.
func Of(_ string) string { return "" }
