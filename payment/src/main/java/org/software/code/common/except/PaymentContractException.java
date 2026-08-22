package org.software.code.common.except;
import lombok.Getter;
import org.springframework.http.HttpStatus;
@Getter
public class PaymentContractException extends RuntimeException {
    private final HttpStatus status; private final int code;
    public PaymentContractException(HttpStatus status,int code,String message){super(message);this.status=status;this.code=code;}
}
