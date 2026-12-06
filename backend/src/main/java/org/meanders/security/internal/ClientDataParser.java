// REQ: REQ-13-020
// REQ: REQ-13-066
// REQ: REQ-13-071
// REQ: REQ-28-001
package org.meanders.security.internal;

import static java.nio.charset.CodingErrorAction.REPORT;
import static java.nio.charset.StandardCharsets.UTF_8;
import static org.meanders.security.api.WebAuthnVerifier.MAX_JSON_BYTES;

import java.nio.ByteBuffer;
import java.nio.charset.CharacterCodingException;
import java.util.*;
import org.meanders.kernel.error.*;

/** Strict flat JSON parser for WebAuthn clientDataJSON byte payloads. */
final class ClientDataParser {
    private static final ErrorCode INVALID_JSON =
            ErrorCode.of("security.webauthn.invalid_client_data");
    record ClientData(
            String type, String challenge, String origin, boolean crossOrigin) {
    }
    private final String src;
    private int pos;
    private ClientDataParser(String src) { this.src = src; }
    static Result<ClientData> parse(byte[] rawJson) {
        if (rawJson.length > MAX_JSON_BYTES) { return err("Too large"); }
        try {
            String text = UTF_8.newDecoder().onMalformedInput(REPORT)
                    .onUnmappableCharacter(REPORT)
                    .decode(ByteBuffer.wrap(rawJson)).toString();
            return new ClientDataParser(text).parseObject();
        } catch (CharacterCodingException e) { return err("Invalid UTF-8"); }
    }
    private Result<ClientData> parseObject() {
        skipWs();
        if (!consume('{')) { return err("Expected JSON object"); }
        Map<String, Object> fields = new HashMap<>();
        if (parseEntries(fields) instanceof Result.Err<Boolean>(var e)) {
            return err(e);
        }
        if (!consume('}')) { return err("Expected closing brace"); }
        skipWs();
        return pos == src.length() ? extract(fields) : err("Trailing JSON");
    }
    private Result<Boolean> parseEntries(Map<String, Object> fields) {
        while (true) {
            skipWs();
            Result<String> kr = readString();
            if (kr instanceof Result.Err<String>(var e)) { return err(e); }
            String key = kr.orElseThrow();
            if (fields.containsKey(key)) { return err("Dup key"); }
            skipWs();
            if (!consume(':')) { return err("Expected colon"); }
            skipWs();
            Result<Object> vr = readValue();
            if (vr instanceof Result.Err<Object>(var e)) { return err(e); }
            fields.put(key, vr.orElseThrow());
            skipWs();
            if (!consume(',')) { return Result.ok(true); }
        }
    }
    private Result<ClientData> extract(Map<String, Object> fields) {
        if (!(fields.get("type") instanceof String t)
                || !(fields.get("challenge") instanceof String ch)
                || !(fields.get("origin") instanceof String o)) {
            return err("Missing clientDataJSON fields");
        }
        Object x = fields.get("crossOrigin");
        if (x != null && !(x instanceof Boolean)) { return err("Bad cross"); }
        return Result.ok(new ClientData(t, ch, o, Boolean.TRUE.equals(x)));
    }
    private Result<Object> readValue() {
        if (peek() == '"') { return readString().map(s -> s); }
        if (src.startsWith("true", pos)) { pos += 4; return Result.ok(true); }
        if (src.startsWith("false", pos)) { pos += 5; return Result.ok(false); }
        return err("Unsupported JSON value");
    }
    private Result<String> readString() {
        if (!consume('"')) { return err("Expected string"); }
        StringBuilder sb = new StringBuilder();
        while (pos < src.length()) {
            char c = src.charAt(pos++);
            if (c == '"') { return Result.ok(sb.toString()); }
            if (c < 0x20) { return err("Control character in JSON string"); }
            if (c == '\\') {
                char e = peek();
                if ("\"\\/".indexOf(e) < 0) { return err("Bad JSON escape"); }
                pos++;
                sb.append(e);
            } else { sb.append(c); }
        }
        return err("Unterminated JSON string");
    }
    private void skipWs() { while (" \t\n\r".indexOf(peek()) >= 0) { pos++; } }
    private char peek() { return pos < src.length() ? src.charAt(pos) : '\0'; }
    private boolean consume(char exp) {
        if (peek() != exp) { return false; }
        pos++;
        return true;
    }
    private static <T> Result<T> err(DomainError e) { return Result.err(e); }
    private static <T> Result<T> err(String m) {
        return Result.err(new DomainError.AuthFailed(INVALID_JSON, m));
    }
}
