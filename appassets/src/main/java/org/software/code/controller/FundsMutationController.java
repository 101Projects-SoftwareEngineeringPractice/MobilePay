package org.software.code.controller;

import org.software.code.dto.FundsMutationRequest;
import org.software.code.service.FundsMutationService;
import org.software.code.vo.FundsMutationVo;
import org.springframework.web.bind.annotation.*;
import org.springframework.http.ResponseEntity;
import javax.validation.Valid;
import java.util.Collections;
import java.util.Map;

@RestController
@RequestMapping("/assets/funds-mutations")
public class FundsMutationController {
    private final FundsMutationService service;
    public FundsMutationController(FundsMutationService service) { this.service = service; }

    @PostMapping
    public FundsMutationVo debit(@Valid @RequestBody FundsMutationRequest request) { return service.debit(request); }

    @GetMapping
    public ResponseEntity<FundsMutationVo> findByIdentity(
            @RequestParam Long payerId,
            @RequestParam String operationType,
            @RequestParam String idempotencyKey) {
        FundsMutationVo result = service.findByIdentity(payerId, operationType, idempotencyKey);
        return result == null ? ResponseEntity.notFound().build() : ResponseEntity.ok(result);
    }

    @ExceptionHandler(org.springframework.web.server.ResponseStatusException.class)
    public ResponseEntity<Map<String, String>> conflict(org.springframework.web.server.ResponseStatusException exception) {
        return ResponseEntity.status(exception.getStatus())
                .body(Collections.singletonMap("error", exception.getReason()));
    }
}
