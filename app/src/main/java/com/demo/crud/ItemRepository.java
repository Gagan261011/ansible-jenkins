package com.demo.crud;

import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.stereotype.Repository;

import java.util.List;

/**
 * Repository interface for Item entities.
 * Spring Data JPA automatically provides implementation.
 */
@Repository
public interface ItemRepository extends JpaRepository<Item, Long> {
    
    /**
     * Find items by name (case-insensitive, containing)
     */
    List<Item> findByNameContainingIgnoreCase(String name);
    
    /**
     * Find items with quantity greater than specified value
     */
    List<Item> findByQuantityGreaterThan(int quantity);
}
