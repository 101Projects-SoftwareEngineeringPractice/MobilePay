package org.software.code.service;
import org.software.code.common.result.Result;
import org.software.code.dto.PaymentConfirmDto;
import org.software.code.vo.PaymentConfirmVo;
import org.springframework.http.HttpStatus;
public interface V2PaymentService {
    Outcome confirm(String authorization, String key, PaymentConfirmDto request);
    class Outcome {
        private final Result<PaymentConfirmVo> result; private final boolean replayed; private final HttpStatus status;
        public Outcome(Result<PaymentConfirmVo> result,boolean replayed,HttpStatus status){this.result=result;this.replayed=replayed;this.status=status;}
        public Result<PaymentConfirmVo> getResult(){return result;} public boolean isReplayed(){return replayed;}
        public HttpStatus getStatus(){return status;}
    }
}
