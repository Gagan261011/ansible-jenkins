package com.demo.crud;

import org.springframework.boot.SpringApplication;
import org.springframework.boot.autoconfigure.SpringBootApplication;

/**
 * Main Spring Boot Application class for the CRUD demo.
 * 
 * This application provides a simple REST API for managing Items
 * with an H2 in-memory database backend.
 */
@SpringBootApplication
public class CrudApplication {

    public static void main(String[] args) {
        SpringApplication.run(CrudApplication.class, args);
        System.out.println("============================================");
        System.out.println("  CRUD Application Started Successfully!");
        System.out.println("  Endpoints: http://localhost:8080/items");
        System.out.println("  H2 Console: http://localhost:8080/h2-console");
        System.out.println("============================================");
    }
}
