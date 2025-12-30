package com.demo.crud;

import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.*;

import java.util.HashMap;
import java.util.List;
import java.util.Map;

/**
 * REST Controller for Item CRUD operations.
 * 
 * Endpoints:
 * - GET    /items       - Get all items
 * - GET    /items/{id}  - Get item by ID
 * - POST   /items       - Create new item
 * - PUT    /items/{id}  - Update existing item
 * - DELETE /items/{id}  - Delete item
 */
@RestController
@RequestMapping("/items")
@CrossOrigin(origins = "*")
public class ItemController {

    private final ItemRepository repository;

    @Autowired
    public ItemController(ItemRepository repository) {
        this.repository = repository;
    }

    /**
     * GET /items - Retrieve all items
     */
    @GetMapping
    public ResponseEntity<List<Item>> getAllItems() {
        List<Item> items = repository.findAll();
        return ResponseEntity.ok(items);
    }

    /**
     * GET /items/{id} - Retrieve item by ID
     */
    @GetMapping("/{id}")
    public ResponseEntity<?> getItemById(@PathVariable Long id) {
        return repository.findById(id)
                .map(ResponseEntity::ok)
                .orElse(ResponseEntity.notFound().build());
    }

    /**
     * POST /items - Create a new item
     */
    @PostMapping
    public ResponseEntity<Item> createItem(@RequestBody Item item) {
        if (item.getName() == null || item.getName().trim().isEmpty()) {
            return ResponseEntity.badRequest().build();
        }
        Item savedItem = repository.save(item);
        return ResponseEntity.status(HttpStatus.CREATED).body(savedItem);
    }

    /**
     * PUT /items/{id} - Update an existing item
     */
    @PutMapping("/{id}")
    public ResponseEntity<?> updateItem(@PathVariable Long id, @RequestBody Item itemUpdate) {
        return repository.findById(id)
                .map(existingItem -> {
                    if (itemUpdate.getName() != null && !itemUpdate.getName().trim().isEmpty()) {
                        existingItem.setName(itemUpdate.getName());
                    }
                    existingItem.setQuantity(itemUpdate.getQuantity());
                    Item savedItem = repository.save(existingItem);
                    return ResponseEntity.ok(savedItem);
                })
                .orElse(ResponseEntity.notFound().build());
    }

    /**
     * DELETE /items/{id} - Delete an item
     */
    @DeleteMapping("/{id}")
    public ResponseEntity<?> deleteItem(@PathVariable Long id) {
        return repository.findById(id)
                .map(item -> {
                    repository.delete(item);
                    Map<String, String> response = new HashMap<>();
                    response.put("message", "Item deleted successfully");
                    response.put("id", id.toString());
                    return ResponseEntity.ok(response);
                })
                .orElse(ResponseEntity.notFound().build());
    }

    /**
     * GET /items/search?name={name} - Search items by name
     */
    @GetMapping("/search")
    public ResponseEntity<List<Item>> searchItems(@RequestParam String name) {
        List<Item> items = repository.findByNameContainingIgnoreCase(name);
        return ResponseEntity.ok(items);
    }

    /**
     * GET /items/health - Simple health check endpoint
     */
    @GetMapping("/health")
    public ResponseEntity<Map<String, Object>> healthCheck() {
        Map<String, Object> health = new HashMap<>();
        health.put("status", "UP");
        health.put("application", "crud-app");
        health.put("version", "1.0.0");
        health.put("itemCount", repository.count());
        return ResponseEntity.ok(health);
    }
}
