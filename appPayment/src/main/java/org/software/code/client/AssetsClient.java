package org.software.code.client;

import org.springframework.cloud.openfeign.FeignClient;
import org.springframework.web.bind.annotation.*;
import java.math.BigDecimal;
import org.software.code.dto.FundsMutationRequest;
import org.software.code.vo.FundsMutationVo;

/**
 * 资产服务Feign客户端
 * 用于appPayment模块调用appAssets服务
 */
@FeignClient(name = "appAssets", path = "/assets")
public interface AssetsClient {

    @PostMapping("/funds-mutations")
    FundsMutationVo createFundsMutation(@RequestBody FundsMutationRequest request);

    @GetMapping("/funds-mutations")
    FundsMutationVo findFundsMutation(@RequestParam("payerId") Long payerId,
                                      @RequestParam("operationType") String operationType,
                                      @RequestParam("idempotencyKey") String idempotencyKey);

    /**
     * 获取用户余额
     */
    @GetMapping("/balance/{userId}")
    BigDecimal getUserBalance(@PathVariable("userId") Long userId);

    /**
     * 扣减用户余额
     */
    @PostMapping("/balance/{userId}/deduct")
    Boolean deductBalance(@PathVariable("userId") Long userId,
                        @RequestParam("amount") BigDecimal amount,
                        @RequestParam("description") String description);

    /**
     * 增加用户余额
     */
    @PostMapping("/balance/{userId}/add")
    Boolean addBalance(@PathVariable("userId") Long userId,
                     @RequestParam("amount") BigDecimal amount,
                     @RequestParam("description") String description);

    /**
     * 创建交易记录
     */
    @PostMapping("/transaction-record")
    Boolean createTransactionRecord(@RequestBody Object transactionRecord);
} 
