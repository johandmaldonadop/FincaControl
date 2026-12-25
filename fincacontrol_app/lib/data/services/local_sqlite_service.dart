import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../../domain/models/app_models.dart';

/// Base de Datos Local Ligera del Teléfono Android (Exactamente las 3 tablas especificadas):
/// 1. cache_padron_activo
/// 2. cache_referencia_resumen
/// 3. cola_envios_campo (Outbox FIFO)
class LocalSqliteService {
  final bool usarMemoria;
  Database? _db;

  LocalSqliteService({this.usarMemoria = false});

  final List<AnimalCache> _webPadronFallback = [];
  final Map<String, String> _webRefFallback = {};
  final List<OperacionColaCampo> _webColaFallback = [];

  Future<void> init() async {
    if (kIsWeb || usarMemoria) return;
    if (_db != null) return;

    final dbFolder = await getDatabasesPath();
    final fullPath = p.join(dbFolder, 'fincacontrol_local_v1.db');

    _db = await openDatabase(
      fullPath,
      version: 3,
      onOpen: (db) async {
        // MEJ-14: Habilitar modo WAL para lecturas concurrentes rápidas y menor latencia de disco
        try {
          await db.rawQuery('PRAGMA journal_mode = WAL;');
        } catch (_) {}
      },
      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE cache_padron_activo (
            id_animal TEXT PRIMARY KEY,
            numero_identificador TEXT NOT NULL UNIQUE,
            hierro TEXT NOT NULL,
            nombre_alias TEXT NOT NULL,
            sexo TEXT NOT NULL,
            fecha_nacimiento TEXT,
            id_raza TEXT,
            nombre_raza TEXT NOT NULL,
            id_lote TEXT,
            nombre_lote TEXT,
            proposito TEXT DEFAULT 'Doble Propósito',
            condicion_fisiologica TEXT NOT NULL,
            esta_prenada INTEGER,
            fecha_ultimo_servicio TEXT,
            tipo_servicio_actual TEXT,
            id_padrote_actual TEXT,
            numero_padrote_actual TEXT,
            nombre_padrote_actual TEXT,
            id_toro_inseminacion_actual TEXT,
            codigo_toro_ia_actual TEXT,
            nombre_toro_ia_actual TEXT,
            fecha_ultimo_parto TEXT,
            ultimo_peso_kg REAL NOT NULL,
            numero_madre TEXT,
            numero_padre TEXT,
            fecha_ultimo_pesaje TEXT,
            retiro_leche_vigente_hasta TEXT,
            retiro_carne_vigente_hasta TEXT,
            sincronizado_en TEXT NOT NULL
          );
        ''');
        await db.execute(
          'CREATE INDEX idx_cache_numero ON cache_padron_activo (numero_identificador);',
        );

        await db.execute('''
          CREATE TABLE cache_referencia_resumen (
            clave_cache TEXT PRIMARY KEY,
            contenido_json TEXT NOT NULL,
            actualizado_en TEXT NOT NULL
          );
        ''');

        await db.execute('''
          CREATE TABLE cola_envios_campo (
            clave_envio_origen TEXT PRIMARY KEY,
            tipo_operacion TEXT NOT NULL,
            endpoint_destino TEXT NOT NULL,
            payload_json TEXT NOT NULL,
            fecha_hora_captura TEXT NOT NULL,
            estado_envio TEXT NOT NULL DEFAULT 'PENDIENTE',
            reintentos INTEGER NOT NULL DEFAULT 0,
            detalle_error TEXT
          );
        ''');
        await db.execute(
          'CREATE INDEX idx_cola_orden_fifo ON cola_envios_campo (estado_envio, fecha_hora_captura ASC);',
        );
      },
      onUpgrade: (db, oldVersion, newVersion) async {
        if (oldVersion < 2) {
          for (final col in [
            "ALTER TABLE cache_padron_activo ADD COLUMN id_raza TEXT;",
            "ALTER TABLE cache_padron_activo ADD COLUMN proposito TEXT DEFAULT 'Doble Propósito';",
            "ALTER TABLE cache_padron_activo ADD COLUMN numero_madre TEXT;",
            "ALTER TABLE cache_padron_activo ADD COLUMN numero_padre TEXT;",
          ]) {
            try {
              await db.execute(col);
            } catch (_) {}
          }
        }
        if (oldVersion < 3) {
          for (final col in [
            "ALTER TABLE cache_padron_activo ADD COLUMN fecha_nacimiento TEXT;",
            "ALTER TABLE cache_padron_activo ADD COLUMN id_lote TEXT;",
            "ALTER TABLE cache_padron_activo ADD COLUMN nombre_lote TEXT;",
            "ALTER TABLE cache_padron_activo ADD COLUMN fecha_ultimo_servicio TEXT;",
            "ALTER TABLE cache_padron_activo ADD COLUMN tipo_servicio_actual TEXT;",
            "ALTER TABLE cache_padron_activo ADD COLUMN id_padrote_actual TEXT;",
            "ALTER TABLE cache_padron_activo ADD COLUMN numero_padrote_actual TEXT;",
            "ALTER TABLE cache_padron_activo ADD COLUMN nombre_padrote_actual TEXT;",
            "ALTER TABLE cache_padron_activo ADD COLUMN id_toro_inseminacion_actual TEXT;",
            "ALTER TABLE cache_padron_activo ADD COLUMN codigo_toro_ia_actual TEXT;",
            "ALTER TABLE cache_padron_activo ADD COLUMN nombre_toro_ia_actual TEXT;",
            "ALTER TABLE cache_padron_activo ADD COLUMN fecha_ultimo_parto TEXT;",
          ]) {
            try {
              await db.execute(col);
            } catch (_) {}
          }
          try {
            await db.execute(
              "UPDATE cache_padron_activo SET condicion_fisiologica = 'Vaca escotera' WHERE condicion_fisiologica = 'Vaca seca';",
            );
            await db.execute(
              "UPDATE cache_padron_activo SET condicion_fisiologica = 'Novilla' WHERE condicion_fisiologica = 'Novilla de vientre';",
            );
          } catch (_) {}
        }
      },
    );
  }

  Future<void> guardarPadronActivo(List<AnimalCache> animales) async {
    await init();
    final nowIso = DateTime.now().toIso8601String();
    if (kIsWeb || _db == null) {
      _webPadronFallback
        ..clear()
        ..addAll(animales);
      return;
    }

    // MEJ-14: Usar batch dentro de la transacción para minimizar llamadas al Platform Channel
    await _db!.transaction((txn) async {
      final batch = txn.batch();
      batch.delete('cache_padron_activo');
      for (final a in animales) {
        batch.insert(
          'cache_padron_activo',
          a.toSqlMap(nowIso),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
      await batch.commit(noResult: true);
    });
  }

  Future<void> insertarOActualizarAnimalCache(AnimalCache animal) async {
    await init();
    final nowIso = DateTime.now().toIso8601String();
    if (kIsWeb || _db == null) {
      _webPadronFallback.removeWhere(
        (e) =>
            e.idAnimal == animal.idAnimal ||
            e.numeroIdentificador == animal.numeroIdentificador,
      );
      _webPadronFallback.add(animal);
      return;
    }
    await _db!.insert(
      'cache_padron_activo',
      animal.toSqlMap(nowIso),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> eliminarAnimalDePadronActivo(String idAnimal) async {
    await init();
    if (kIsWeb || _db == null) {
      _webPadronFallback.removeWhere((e) => e.idAnimal == idAnimal);
      return;
    }
    await _db!.delete(
      'cache_padron_activo',
      where: 'id_animal = ?',
      whereArgs: [idAnimal],
    );
  }

  Future<List<AnimalCache>> leerPadronActivo() async {
    await init();
    if (kIsWeb || _db == null) {
      return List<AnimalCache>.from(_webPadronFallback);
    }
    final rows = await _db!.query(
      'cache_padron_activo',
      orderBy: 'numero_identificador ASC',
    );
    return rows.map((r) => AnimalCache.fromApiJson(r)).toList();
  }

  Future<void> guardarReferenciaJson(String clave, Object data) async {
    await init();
    final encoded = jsonEncode(data);
    final nowIso = DateTime.now().toIso8601String();
    if (kIsWeb || _db == null) {
      _webRefFallback[clave] = encoded;
      return;
    }
    await _db!.insert(
      'cache_referencia_resumen',
      {
        'clave_cache': clave,
        'contenido_json': encoded,
        'actualizado_en': nowIso,
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<String?> leerReferenciaJson(String clave) async {
    await init();
    if (kIsWeb || _db == null) {
      return _webRefFallback[clave];
    }
    final rows = await _db!.query(
      'cache_referencia_resumen',
      where: 'clave_cache = ?',
      whereArgs: [clave],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return rows.first['contenido_json']?.toString();
  }

  Future<void> encolarOperacionCampo(OperacionColaCampo op) async {
    await init();
    if (kIsWeb || _db == null) {
      _webColaFallback.add(op);
      return;
    }
    await _db!.insert(
      'cola_envios_campo',
      op.toSqlMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<List<OperacionColaCampo>> leerColaPendienteFifo() async {
    await init();
    if (kIsWeb || _db == null) {
      return List<OperacionColaCampo>.from(_webColaFallback);
    }
    final rows = await _db!.query(
      'cola_envios_campo',
      orderBy: 'fecha_hora_captura ASC',
    );
    return rows.map(OperacionColaCampo.fromSqlMap).toList();
  }

  Future<void> eliminarDeCola(String claveEnvioOrigen) async {
    await init();
    if (kIsWeb || _db == null) {
      _webColaFallback
          .removeWhere((e) => e.claveEnvioOrigen == claveEnvioOrigen);
      return;
    }
    await _db!.delete(
      'cola_envios_campo',
      where: 'clave_envio_origen = ?',
      whereArgs: [claveEnvioOrigen],
    );
  }
}
