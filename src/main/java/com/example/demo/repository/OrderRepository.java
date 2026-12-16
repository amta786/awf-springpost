package com.example.demo.repository;

import com.example.demo.model.OrderEntity;
import java.util.List;
import org.springframework.data.jpa.repository.JpaRepository;

public interface OrderRepository extends JpaRepository<OrderEntity, String> {
    List<OrderEntity> findAllByOrderByCreatedAtDesc();
    List<OrderEntity> findByUserIdOrderByCreatedAtDesc(String userId);
}
