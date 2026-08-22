package org.software.code.service;

import org.software.code.entity.PaymentRequest;
import org.software.code.entity.ReceiptTransaction;
import org.software.code.mapper.PaymentRequestMapper;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Propagation;
import org.springframework.transaction.annotation.Transactional;

@Service
public class PaymentRequestStore {
    private final PaymentRequestMapper requests;
    public PaymentRequestStore(PaymentRequestMapper requests){this.requests=requests;}

    @Transactional(propagation=Propagation.REQUIRES_NEW)
    public boolean claim(PaymentRequest request){return requests.claim(request)==1;}

    @Transactional(readOnly=true,propagation=Propagation.REQUIRES_NEW)
    public PaymentRequest find(Long payerId,String operationType,String key){return requests.findByIdentity(payerId,operationType,key);}

    @Transactional(propagation=Propagation.REQUIRES_NEW)
    public void complete(PaymentRequest request,ReceiptTransaction receipt){if(receipt!=null)requests.insertReceiptIgnore(receipt);requests.updateById(request);}

    @Transactional(propagation=Propagation.REQUIRES_NEW)
    public void markUnknown(String requestId){requests.markUnknown(requestId);}

    @Transactional(propagation=Propagation.REQUIRES_NEW)
    public void releaseBeforeMutation(PaymentRequest request){requests.deleteById(request.getId());}
}
