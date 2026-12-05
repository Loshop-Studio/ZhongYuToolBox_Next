package tb

import (
	"encoding/base64"
	"sync/atomic"
)

func encodeBase64(data []byte) string {
	return base64.StdEncoding.EncodeToString(data)
}

func decodeBase64(value string) ([]byte, error) {
	return base64.StdEncoding.DecodeString(value)
}

type eventSubscription struct {
	name    string
	handler func(*Ctx, map[string]any)
}

func (s *session) nextSubscription() int64 {
	return atomic.AddInt64(&s.subSeq, 1)
}
