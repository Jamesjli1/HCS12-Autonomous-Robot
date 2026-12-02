# HCS12 Autonomous Robot 

**Course:** COE 538 – Microprocessor Systems  
**School:** Toronto Metropolitan University  
**Project:** Autonomous Line Following Robot  
**Platform:** Freescale CodeWarrior / HCS12 Assembly  
**Hardware:** Eebot mobile robot

---

## Objectives

- Develop an **autonomous robot** programmed in HCS12 Assembly.
- Implement a **Finite State Machine (FSM)** to control robot navigation.
- Use optical sensors to detect course markings and guide robot movement.
- Implement motor control for:
  - Forward and reverse movement
  - Left and right turns
  - 90° and 180° rotations
- Calibrate sensor readings and motor timing to improve navigation accuracy.
- Navigate a predefined course containing straight paths, intersections, and turns.

---

## System Overview

The robot uses sensor feedback and a finite-state-machine-based control system to navigate a predefined course.
- Optical sensors detect the robot's position relative to the track.
- Sensor readings are processed to determine steering corrections.
- An FSM controls movement and navigation states.
- Motor-control routines execute forward movement, turning, and stopping.

---

## Repository Structure

    Sources/
    ├── main.asm                  # Main HCS12 assembly program and navigation logic
    └── derivative.inc            # HCS12 register and hardware definitions

    prm/
    └── burner.bbl                # CodeWarrior linker/burner configuration

    Project_Data/                 # CodeWarrior project settings and generated files

    Project.mcp                   # CodeWarrior project file
    Full_Chip_Simulation.ini      # Simulator configuration
    HCS12_Serial_Monitor.ini      # Hardware debugging configuration
    coe538robot.mp4               # Robot course demonstration

The main implementation is located in **Sources/main.asm**, containing the robot's state machine, sensor processing, navigation logic, and motor-control routines.

---

## Demonstration

[Watch Robot Course Demonstration](https://drive.google.com/file/d/1Rwxmi3sMQmFZmuqgeqt1T8gGpIgedi3m/view?t=2.571)

---
