# Sudoku_zig
Sudoku written in ZIG wit a Webserver and a Database

### Architektur & Datenhaltung

Dieses Projekt nutzt eine **3-Schichten-Architektur**, um eine strikte Trennung zwischen Benutzeroberfläche, Backend-Logik und Datenspeicherung zu gewährleisten.



### 1. Datenbankschema (SQLite)
Die Datenspeicherung wird mit **SQLite** gemacht. Die Wahl fiel auf SQLite aufgrund der Portabilität (einzelne Datenbankdatei) und der hohen Zuverlässigkeit bei geringem Konfigurationsaufwand. Zudem ist das Filtern effizienter, als in einem CSV oder JSON-Format.


Die DB umfasst drei zentrale Tabellen:
* **`users`**: Verwaltung der Benutzerkonten (Username, Passwort).
* **`sudokus`**: Ein Pool aus generierten Rätseln inklusive Lösungen und Schwierigkeitsgraden.
* **`user_progress`**: Eine Verknüpfungstabelle, die speichert, welche Benutzer welche Rätsel bereits erfolgreich gelöst haben (**m:n-Beziehung**).

### 2. Relationenmodell: Sudoku-Projekt

users (<u>id</u>, username NOT NULL UNIQUE, password NOT NULL)

sudokus (<u>id</u>, difficulty NOT NULL, grid NOT NULL, solution NOT NULL)

user_progress (<u>user_id</u>, <u>sudoku_id</u>)


## Datenbank-Management & API-Schnittstelle

Die Verwaltung der Tabellen erfolgt nicht durch direkte SQL-Eingaben des Nutzers, sondern über eine programmierte Schnittstelle im Backend.

### 1. Die API-Technologie (sqlite3 & FastAPI)
Zur Bearbeitung der Tabellen wird die **Python `sqlite3`-Bibliothek** innerhalb des **FastAPI**-Frameworks genutzt. 
* **Funktionsweise**: Wenn der Zig-Client eine Anfrage (z.B. einen Login oder einen Speicherstand) sendet, ruft das Backend eine spezifische Python-Funktion auf, die eine Verbindung zur `sudoku.db` öffnet und die SQL-Befehle sicher ausführt.

### 2. Syntax der Tabellen-Bearbeitung
Um die Datenbank vor Angriffen zu schützen und die Datenkonsistenz zu wahren, werden alle Tabellen-Operationen über **Cursor-Objekte** und **Prepared Statements** abgewickelt.

#### Beispiel: Einen neuen Fortschritt speichern
Wenn ein Benutzer ein Sudoku löst, sieht die entscheidende Zeile im Python-Backend wie folgt aus:

```python
# Die '?' sind Platzhalter, die SQL-Injection verhindern
cursor.execute(
    "INSERT OR IGNORE INTO user_progress (user_id, sudoku_id) VALUES (?, ?)", 
    (user_id, sudoku_id)
)
db_connection.commit()
```

###


### 2. Backend-API (FastAPI)
Zwischen dem Zig-Client und der Datenbank fungiert ein **Python-Backend (FastAPI)** als Vermittler. Diese Abstraktionsschicht bietet folgende Vorteile:

* **Sicherheit**: Direkte Datenbankzugriffe vom Client werden unterbunden.
* **Datenintegrität**: Der Server validiert eingehende Sudoku-Daten, bevor sie persistiert werden.
* **Zentralisierte Logik**: Die Auswahl von Rätseln, die ein Nutzer noch nicht gelöst hat, erfolgt serverseitig über effiziente **SQL-Joins**.

### 3. Kommunikationsprotokoll
Der Datenaustausch zwischen dem Zig-Client und dem Backend erfolgt über eine **REST-API** mittels HTTP-Requests.

* **Format**: Alle Daten werden im **JSON-Format** übertragen.
* **Sicherheit (Prepared Statements)**: Zur Abwehr von **SQL-Injection-Angriffen** verwendet das Backend konsequent Prepared Statements (Platzhalter-Syntax). Benutzereingaben werden strikt von den SQL-Befehlen getrennt verarbeitet.

### 4. Datenfluss-Beispiel
1.  **Generierung**: Ein neues Sudoku wird im Zig-Client generiert.
2.  **Übertragung**: Der Client sendet ein JSON-Objekt via `POST` an den Endpunkt `/add-sudoku`.
3.  **Persistierung**: Der FastAPI-Server empfängt das Objekt, bereitet den SQL-Befehl vor und schreibt die Daten sicher in die `sudoku.db`.
4.  **Synchronisation**: Beim nächsten Login ruft der Client über den Server den aktuellen Fortschritt ab, um ausschließlich ungelöste Rätsel zu präsentieren.