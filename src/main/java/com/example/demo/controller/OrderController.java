package com.example.demo.controller;

import com.example.demo.config.UtcLocalDateTimeCodec;
import com.example.demo.model.OrderEntity;
import com.example.demo.repository.OrderRepository;
import com.example.demo.repository.PaymentRepository;
import java.util.List;
import java.util.Map;
import java.util.UUID;
import org.springframework.http.ResponseEntity;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.web.bind.annotation.DeleteMapping;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.PutMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;

@RestController
@RequestMapping("/api/v1/orders")
public class OrderController {

    private final OrderRepository orderRepository;
    private final PaymentRepository paymentRepository;

    public OrderController(OrderRepository orderRepository, PaymentRepository paymentRepository) {
        this.orderRepository = orderRepository;
        this.paymentRepository = paymentRepository;
    }

    @GetMapping
    public List<OrderEntity> list(@RequestParam(required = false) String userId) {
        if (userId != null && !userId.isBlank()) {
            return orderRepository.findByUserIdOrderByCreatedAtDesc(userId.trim());
        }
        return orderRepository.findAllByOrderByCreatedAtDesc();
    }

    @GetMapping("/{id}")
    public ResponseEntity<OrderEntity> getById(@PathVariable String id) {
        return orderRepository.findById(id)
                .map(ResponseEntity::ok)
                .orElseGet(() -> ResponseEntity.notFound().build());
    }

    @PostMapping
    public ResponseEntity<OrderEntity> create(@RequestBody OrderEntity payload) {
        String id = (payload.getId() != null && !payload.getId().isBlank())
                ? payload.getId().trim()
                : "ord_" + UUID.randomUUID().toString().replace("-", "").substring(0, 12);
        return ResponseEntity.ok(upsertInternal(id, payload));
    }

    @PutMapping("/{id}")
    public ResponseEntity<OrderEntity> upsert(@PathVariable String id, @RequestBody OrderEntity payload) {
        return ResponseEntity.ok(upsertInternal(id, payload));
    }

    @DeleteMapping("/{id}")
    @Transactional
    public ResponseEntity<Map<String, Boolean>> delete(@PathVariable String id) {
        paymentRepository.deleteByOrderId(id);
        if (orderRepository.existsById(id)) {
            orderRepository.deleteById(id);
        }
        return ResponseEntity.ok(Map.of("deleted", true));
    }

    private OrderEntity upsertInternal(String id, OrderEntity payload) {
        OrderEntity target = orderRepository.findById(id).orElseGet(OrderEntity::new);
        if (target.getId() == null) {
            target.setId(id);
            target.setCreatedAt(payload.getCreatedAt() != null ? payload.getCreatedAt() : UtcLocalDateTimeCodec.nowUtc());
        }
        target.setUserId(payload.getUserId());
        target.setGuestEmail(payload.getGuestEmail());
        target.setCurrency(payload.getCurrency() != null ? payload.getCurrency() : "USD");
        target.setItems(payload.getItems() != null ? payload.getItems() : "[]");
        target.setShippingAddress(payload.getShippingAddress() != null ? payload.getShippingAddress() : "{}");
        target.setBillingAddress(payload.getBillingAddress() != null ? payload.getBillingAddress() : "{}");
        target.setPaymentMethod(payload.getPaymentMethod() != null ? payload.getPaymentMethod() : "Credit Card");
        target.setPaymentStatus(payload.getPaymentStatus() != null ? payload.getPaymentStatus() : "pending");
        target.setOrderStatus(payload.getOrderStatus() != null ? payload.getOrderStatus() : "processing");
        target.setCouponApplied(payload.getCouponApplied());
        target.setDiscountAmount(payload.getDiscountAmount() != null ? payload.getDiscountAmount() : 0.0);
        target.setTaxAmount(payload.getTaxAmount() != null ? payload.getTaxAmount() : 0.0);
        target.setShippingCost(payload.getShippingCost() != null ? payload.getShippingCost() : 0.0);
        target.setTotalAmount(payload.getTotalAmount() != null ? payload.getTotalAmount() : 0.0);
        target.setStockDeducted(payload.getStockDeducted() != null ? payload.getStockDeducted() : true);
        target.setGatewayOrderId(payload.getGatewayOrderId());
        target.setPaymentMode(payload.getPaymentMode() != null ? payload.getPaymentMode() : "sandbox");
        target.setTransactionId(payload.getTransactionId());
        target.setShippingCarrier(payload.getShippingCarrier());
        target.setShippingService(payload.getShippingService());
        target.setShippingLabelUrl(payload.getShippingLabelUrl());
        target.setShippingTrackUrl(payload.getShippingTrackUrl());
        target.setEnviaShipmentId(payload.getEnviaShipmentId());
        target.setTrackingNumber(payload.getTrackingNumber());
        target.setTrackingCarrier(payload.getTrackingCarrier());
        target.setTrackingHistory(payload.getTrackingHistory() != null ? payload.getTrackingHistory() : "[]");
        return orderRepository.save(target);
    }
}
