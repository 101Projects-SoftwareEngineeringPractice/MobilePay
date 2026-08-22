package org.software.code.service.impl;

import org.software.code.dto.FundsMutationRequest;
import org.software.code.entity.AssetLedgerEntry;
import org.software.code.entity.FundsMutation;
import org.software.code.mapper.FundsMutationMapper;
import org.software.code.service.FundsMutationService;
import org.software.code.vo.FundsMutationVo;
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.web.server.ResponseStatusException;
import java.math.BigDecimal;
import java.nio.charset.StandardCharsets;
import java.security.*;
import java.time.LocalDateTime;
import java.util.UUID;
import org.software.code.observability.IdempotencyObservability;

@Service
public class FundsMutationServiceImpl implements FundsMutationService {
    private final FundsMutationMapper mapper;
    private final IdempotencyObservability observability;

    public FundsMutationServiceImpl(FundsMutationMapper mapper,IdempotencyObservability observability) { this.mapper = mapper;this.observability=observability; }

    @Override
    @Transactional
    public FundsMutationVo debit(FundsMutationRequest request) {
        long started=System.currentTimeMillis();
        String correlation=observability.correlationDigest(request.getIdempotencyKey());
        String fingerprint = fingerprint(request);
        FundsMutation candidate = new FundsMutation();
        candidate.setId(UUID.randomUUID().toString());
        candidate.setPayerId(request.getPayerId());
        candidate.setOperationType(request.getOperationType());
        candidate.setIdempotencyKey(request.getIdempotencyKey());
        candidate.setRequestFingerprint(fingerprint);
        candidate.setAmount(request.getAmount());

        boolean claimed = mapper.claim(candidate) == 1;
        FundsMutation mutation = mapper.lockByIdentity(request.getPayerId(), request.getOperationType(), request.getIdempotencyKey());
        if (!fingerprint.equals(mutation.getRequestFingerprint())) {
            observability.fundsMutation("conflict","key_reused",correlation,System.currentTimeMillis()-started);
            throw new ResponseStatusException(HttpStatus.CONFLICT, "IDEMPOTENCY_KEY_REUSED");
        }
        if (!claimed) {
            FundsMutationVo result=toVo(mutation,true);
            observability.fundsMutation("replay",outcome(result),correlation,System.currentTimeMillis()-started);
            return result;
        }

        if (mapper.deductIfSufficient(request.getPayerId(), request.getAmount()) == 0) {
            BigDecimal balance = mapper.findBalance(request.getPayerId());
            mapper.completeInsufficient(mutation.getId(), balance == null ? BigDecimal.ZERO : balance);
            FundsMutationVo result=load(request,false);
            observability.fundsMutation("first",outcome(result),correlation,System.currentTimeMillis()-started);
            return result;
        }

        AssetLedgerEntry ledger = new AssetLedgerEntry();
        ledger.setTransferNumber("FM" + UUID.randomUUID().toString().replace("-", ""));
        ledger.setUserId(request.getPayerId());
        ledger.setUserName(request.getPayerName() == null || request.getPayerName().trim().isEmpty() ? "User " + request.getPayerId() : request.getPayerName());
        ledger.setType(2);
        ledger.setTargetId(request.getTargetId());
        ledger.setTargetType(request.getTargetType());
        ledger.setTargetName(request.getTargetName());
        ledger.setBizCategory(request.getBizCategory());
        ledger.setAmount(request.getAmount());
        ledger.setCompleteTime(LocalDateTime.now());
        ledger.setRemark(request.getDescription() == null ? "Scan payment debit" : request.getDescription());
        mapper.insertAssetLedgerEntry(ledger);
        mapper.completeSuccess(mutation.getId(), mapper.findBalance(request.getPayerId()), ledger);
        FundsMutationVo result=load(request,false);
        observability.fundsMutation("first",outcome(result),correlation,System.currentTimeMillis()-started);
        return result;
    }

    @Override
    @Transactional(readOnly = true)
    public FundsMutationVo findByIdentity(Long payerId, String operationType, String idempotencyKey) {
        FundsMutation mutation = mapper.findByIdentity(payerId, operationType, idempotencyKey);
        observability.lookup(mutation==null?"missing":"found",observability.correlationDigest(idempotencyKey));
        return mutation == null ? null : toVo(mutation, true);
    }

    private FundsMutationVo load(FundsMutationRequest request, boolean replayed) {
        return toVo(mapper.lockByIdentity(request.getPayerId(), request.getOperationType(), request.getIdempotencyKey()), replayed);
    }

    private FundsMutationVo toVo(FundsMutation mutation, boolean replayed) {
        if (!"SUCCEEDED".equals(mutation.getOutcome()) && !"INSUFFICIENT_FUNDS".equals(mutation.getOutcome()))
            throw new IllegalStateException("Funds Mutation has no terminal result");
        return new FundsMutationVo(mutation.getId(), mutation.getOutcome(), mutation.getResultingBalance(), mutation.getAssetLedgerEntryId(), mutation.getAssetLedgerEntryNumber(), mutation.getCompletedAt(), replayed);
    }

    private String fingerprint(FundsMutationRequest request) {
        String canonical = part(String.valueOf(request.getPayerId())) + part(request.getOperationType())
                + part(request.getAmount().stripTrailingZeros().toPlainString()) + part(String.valueOf(request.getTargetId()))
                + part(String.valueOf(request.getTargetType())) + part(request.getTargetName())
                + part(String.valueOf(request.getBizCategory())) + part(nullable(request.getPayerName()))
                + part(nullable(request.getDescription()));
        try {
            byte[] digest = MessageDigest.getInstance("SHA-256").digest(canonical.getBytes(StandardCharsets.UTF_8));
            StringBuilder hex = new StringBuilder(64);
            for (byte value : digest) hex.append(String.format("%02x", value & 0xff));
            return hex.toString();
        } catch (NoSuchAlgorithmException exception) { throw new IllegalStateException(exception); }
    }

    private String part(String value) { return value.length() + ":" + value; }

    private String nullable(String value) { return value == null ? "<null>" : value; }
    private String outcome(FundsMutationVo result){return "SUCCEEDED".equals(result.getOutcome())?"succeeded":"rejected";}
}
