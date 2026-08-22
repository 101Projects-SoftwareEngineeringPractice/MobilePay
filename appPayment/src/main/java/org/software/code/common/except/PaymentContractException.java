package org.software.code.common.except;
import lombok.Getter;
import org.springframework.http.HttpStatus;
@Getter
public class PaymentContractException extends RuntimeException {
    private final HttpStatus status; private final int code; private final Integer retryAfterSeconds;
    public PaymentContractException(HttpStatus status,int code,String message){this(status,code,message,null);}
    public PaymentContractException(HttpStatus status,int code,String message,Integer retryAfterSeconds){super(message);this.status=status;this.code=code;this.retryAfterSeconds=retryAfterSeconds;}
}
