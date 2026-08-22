package org.software.code.service;

import org.software.code.entity.PaymentRequest;
import org.software.code.entity.ReceiptTransaction;
import org.software.code.mapper.PaymentRequestMapper;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Propagation;
import org.springframework.transaction.annotation.Transactional;
import java.util.List;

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
    public void completeLeased(PaymentRequest request,ReceiptTransaction receipt){
        if(receipt!=null)requests.insertReceiptIgnore(receipt);
        if(requests.completeIfLeaseHeld(request)!=1)throw new IllegalStateException("Payment Request recovery lease was lost");
    }

    @Transactional(readOnly=true,propagation=Propagation.REQUIRES_NEW)
    public List<String> findRecoverableIds(long stuckMillis,int limit){return requests.findRecoverableIds(Math.multiplyExact(stuckMillis,1000L),limit);}

    @Transactional(readOnly=true,propagation=Propagation.REQUIRES_NEW)
    public int countStuck(long stuckMillis){return requests.countStuck(Math.multiplyExact(stuckMillis,1000L));}

    @Transactional(propagation=Propagation.REQUIRES_NEW)
    public boolean acquireLease(String id,String owner,long stuckMillis,long leaseMillis){return requests.acquireLease(id,owner,Math.multiplyExact(stuckMillis,1000L),Math.multiplyExact(leaseMillis,1000L))==1;}

    @Transactional(readOnly=true,propagation=Propagation.REQUIRES_NEW)
    public PaymentRequest findById(String id){return requests.selectById(id);}

    @Transactional(propagation=Propagation.REQUIRES_NEW)
    public void markUnknown(String requestId){requests.markUnknown(requestId);}

    @Transactional(propagation=Propagation.REQUIRES_NEW)
    public void releaseBeforeMutation(PaymentRequest request){requests.deleteById(request.getId());}
}
