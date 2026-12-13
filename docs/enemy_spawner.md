# Dokumentasi Enemy Spawner Loop (`Node2D`)

Script implementasi berada pada file [`scripts/enemy_spawner.gd`](../scripts/enemy_spawner.gd) dengan scene musuh reusable di [`scenes/slime.tscn`](../scenes/slime.tscn).

## 1. Tujuan

Menghadirkan musuh secara terus-menerus (looping) di depan pergerakan kamera dan Player, selaras dengan sistem `BackgroundLoop`, sehingga permainan tetap berlanjut tanpa batas setelah boneka tutorial (`Dool`) dan `Slime` pertama dikalahkan.

## 2. Cara Kerja Loop Spawn

1. **Inisialisasi Posisi Spawn Awal**:
   - Jika `auto_detect_existing_enemies` aktif, spawner mendeteksi musuh yang sudah ada di scene (`dool` dan `slime`) lalu menetapkan `next_spawn_x` setelah musuh terjauh.
   - Jika tidak ada musuh awal, spawner menggunakan `initial_spawn_x`.
2. **Spawn Otomatis di Luar Layar Kanan**:
   - Pada setiap `_physics_process`, spawner menghitung batas kanan layar kamera (`camera_right`).
   - Ketika `next_spawn_x <= camera_right + spawn_ahead_margin` dan jumlah musuh aktif yang di-spawn belum melebihi `max_active_enemies`, spawner memilih scene acak dari `enemy_scenes` (default: `scenes/slime.tscn`) dan memunculkannya di `(spawn_x, spawn_y)`.
   - `next_spawn_x` langsung digeser maju dengan jarak acak antara `min_spawn_distance` dan `max_spawn_distance`.
3. **Sinkronisasi Combat & Cleanup**:
   - Saat Player sedang bertarung (`CameraController.is_paused = true`), kamera berhenti sehingga musuh tidak menumpuk.
   - Musuh yang sudah kalah (`queue_free()`) atau tertinggal jauh di belakang sisi kiri kamera (`camera_left - despawn_behind_margin`) otomatis dibersihkan dari daftar aktif.

## 3. Parameter Inspector (`@export`)

- `enemy_scenes: Array[PackedScene]` — Daftar scene musuh yang dapat di-spawn secara acak (default berisi `res://scenes/slime.tscn`).
- `camera: Camera2D` — Referensi ke `CameraController`.
- `spawn_y: float = 485.0` — Koordinat vertikal posisi spawn musuh.
- `min_spawn_distance: float = 450.0` & `max_spawn_distance: float = 700.0` — Rentang jarak horizontal antar musuh.
- `spawn_ahead_margin: float = 200.0` — Jarak spawn di luar sisi kanan layar agar musuh masuk dengan mulus.
- `despawn_behind_margin: float = 300.0` — Jarak di belakang sisi kiri layar sebelum musuh yang terlewat dihapus.
- `max_active_enemies: int = 5` — Batas maksimum musuh aktif hasil spawner secara bersamaan.
- `auto_detect_existing_enemies: bool = true` — Mulai spawn setelah musuh awal di scene.
- `initial_spawn_x: float = 2250.0` — Posisi X awal jika tidak ada musuh bawaan di scene.
