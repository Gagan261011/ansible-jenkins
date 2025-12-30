package com.demo.crud;

import org.springframework.boot.CommandLineRunner;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;

/**
 * Configuration class to initialize sample data on startup.
 */
@Configuration
public class DataInitializer {

    @Bean
    public CommandLineRunner initData(ItemRepository repository) {
        return args -> {
            // Only initialize if database is empty
            if (repository.count() == 0) {
                System.out.println("Initializing sample data...");
                
                repository.save(new Item("Laptop", 10));
                repository.save(new Item("Mouse", 50));
                repository.save(new Item("Keyboard", 30));
                repository.save(new Item("Monitor", 15));
                repository.save(new Item("Headphones", 25));
                
                System.out.println("Sample data initialized with " + repository.count() + " items.");
            }
        };
    }
}
