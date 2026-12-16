package com.example.demo.controller;

import java.util.Map;
import java.util.regex.Pattern;
import org.springframework.dao.DataIntegrityViolationException;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.http.converter.HttpMessageNotReadableException;
import org.springframework.web.bind.MethodArgumentNotValidException;
import org.springframework.web.bind.annotation.ExceptionHandler;
import org.springframework.web.bind.annotation.RestControllerAdvice;

@RestControllerAdvice
public class GlobalExceptionHandler {

    private static final Pattern PG_URL_PATTERN = Pattern.compile("(?i)(jdbc:)?postgres(?:ql)?://[^\\s'\"`]+");
    private static final Pattern NPG_TOKEN_PATTERN = Pattern.compile("\\bnpg_[A-Za-z0-9_-]+");
    private static final Pattern SECRET_KV_PATTERN =
            Pattern.compile("(?i)(password|passwd|pwd|secret|token|apikey|api_key)\\s*[:=]\\s*[^\\s,;,'\"`&]+");

    @ExceptionHandler(MethodArgumentNotValidException.class)
    public ResponseEntity<Map<String, String>> handleValidation(MethodArgumentNotValidException ex) {
        String msg = ex.getBindingResult().getFieldErrors().stream()
                .findFirst()
                .map(fe -> fe.getField() + " " + (fe.getDefaultMessage() == null ? "is invalid" : fe.getDefaultMessage()))
                .orElse("Invalid request payload.");
        return ResponseEntity.badRequest().body(Map.of("error", "ValidationError", "message", sanitize(msg)));
    }

    @ExceptionHandler({IllegalArgumentException.class, HttpMessageNotReadableException.class})
    public ResponseEntity<Map<String, String>> handleBadRequest(Exception ex) {
        return ResponseEntity.badRequest().body(Map.of("error", "BadRequest", "message", "Invalid request payload."));
    }

    @ExceptionHandler(DataIntegrityViolationException.class)
    public ResponseEntity<Map<String, String>> handleConflict(DataIntegrityViolationException ex) {
        return ResponseEntity.status(HttpStatus.CONFLICT)
                .body(Map.of("error", "Conflict", "message", "Record conflicts with an existing database constraint."));
    }

    @ExceptionHandler(Exception.class)
    public ResponseEntity<Map<String, String>> handleGeneric(Exception ex) {
        return ResponseEntity.status(HttpStatus.INTERNAL_SERVER_ERROR)
                .body(Map.of("error", "InternalServerError", "message", "Unable to complete database operation."));
    }

    private static String sanitize(String input) {
        if (input == null) {
            return "Request error";
        }
        String s = PG_URL_PATTERN.matcher(input).replaceAll("postgresql://[redacted]");
        s = NPG_TOKEN_PATTERN.matcher(s).replaceAll("[redacted]");
        s = SECRET_KV_PATTERN.matcher(s).replaceAll("$1=[redacted]");
        return s.length() > 300 ? s.substring(0, 300) : s;
    }
}
