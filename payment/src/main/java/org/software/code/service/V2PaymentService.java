package org.software.code.service;
import org.software.code.common.result.Result;
import org.software.code.dto.PaymentConfirmDto;
import org.software.code.vo.PaymentConfirmVo;
public interface V2PaymentService {
    Outcome confirm(String authorization, String key, PaymentConfirmDto request);
    class Outcome {
        private final Result<PaymentConfirmVo> result; private final boolean replayed;
        public Outcome(Result<PaymentConfirmVo> result, boolean replayed) { this.result=result; this.replayed=replayed; }
        public Result<PaymentConfirmVo> getResult(){return result;} public boolean isReplayed(){return replayed;}
    }
}
