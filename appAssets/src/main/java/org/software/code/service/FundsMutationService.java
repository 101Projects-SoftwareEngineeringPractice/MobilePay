package org.software.code.service;

import org.software.code.dto.FundsMutationRequest;
import org.software.code.vo.FundsMutationVo;

public interface FundsMutationService {
    FundsMutationVo debit(FundsMutationRequest request);
    FundsMutationVo findByIdentity(Long payerId, String operationType, String idempotencyKey);
}
