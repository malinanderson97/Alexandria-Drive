package main

import (
	"bufio"
	"bytes"
	"context"
	"encoding/json"
	"fmt"
	"io"
	"net/http"
	"strings"
)

// llm talks to llama-server's OpenAI-compatible API.
type llm struct {
	base string
}

type message struct {
	Role    string `json:"role"`
	Content string `json:"content"`
}

func (m *llm) request(ctx context.Context, msgs []message, maxTokens int, temp float64, stream bool) (*http.Response, error) {
	body := map[string]any{
		"messages":     msgs,
		"stream":       stream,
		"temperature":  temp,
		"cache_prompt": true,
		// Answer straight away: thinking models (Qwen 3.5, Gemma 4) are much slower when they reason first.
		"chat_template_kwargs": map[string]any{"enable_thinking": false},
	}
	if maxTokens > 0 {
		body["max_tokens"] = maxTokens
	}
	b, _ := json.Marshal(body)
	req, err := http.NewRequestWithContext(ctx, "POST", m.base+"/v1/chat/completions", bytes.NewReader(b))
	if err != nil {
		return nil, err
	}
	req.Header.Set("Content-Type", "application/json")
	resp, err := http.DefaultClient.Do(req)
	if err != nil {
		return nil, err
	}
	if resp.StatusCode != 200 {
		msg, _ := io.ReadAll(io.LimitReader(resp.Body, 2000))
		resp.Body.Close()
		return nil, fmt.Errorf("AI error (HTTP %d): %s", resp.StatusCode, strings.TrimSpace(string(msg)))
	}
	return resp, nil
}

// complete returns the whole reply at once (used for the short search-words step).
func (m *llm) complete(ctx context.Context, msgs []message, maxTokens int) (string, error) {
	resp, err := m.request(ctx, msgs, maxTokens, 0, false)
	if err != nil {
		return "", err
	}
	defer resp.Body.Close()
	var out struct {
		Choices []struct {
			Message struct {
				Content string `json:"content"`
			} `json:"message"`
		} `json:"choices"`
	}
	if err := json.NewDecoder(resp.Body).Decode(&out); err != nil {
		return "", err
	}
	if len(out.Choices) == 0 {
		return "", nil
	}
	return out.Choices[0].Message.Content, nil
}

// stream calls onToken for each piece of the reply as it is written.
func (m *llm) stream(ctx context.Context, msgs []message, onToken func(string)) error {
	resp, err := m.request(ctx, msgs, 0, 0.4, true)
	if err != nil {
		return err
	}
	defer resp.Body.Close()
	sc := bufio.NewScanner(resp.Body)
	sc.Buffer(make([]byte, 64*1024), 4<<20)
	for sc.Scan() {
		line := sc.Text()
		if !strings.HasPrefix(line, "data:") {
			continue
		}
		data := strings.TrimSpace(strings.TrimPrefix(line, "data:"))
		if data == "[DONE]" {
			break
		}
		var chunk struct {
			Choices []struct {
				Delta struct {
					Content string `json:"content"`
				} `json:"delta"`
			} `json:"choices"`
		}
		if json.Unmarshal([]byte(data), &chunk) == nil && len(chunk.Choices) > 0 && chunk.Choices[0].Delta.Content != "" {
			onToken(chunk.Choices[0].Delta.Content)
		}
	}
	return sc.Err()
}
