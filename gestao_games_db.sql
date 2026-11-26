
CREATE TABLE jogador (
    id_jogador  SERIAL       PRIMARY KEY,
    nickname    VARCHAR(30)  NOT NULL UNIQUE,
    nome        VARCHAR(100) NOT NULL,
    email       VARCHAR(120) NOT NULL UNIQUE,
    senha       VARCHAR(50)  NOT NULL,
    status      VARCHAR(10)  NOT NULL DEFAULT 'ATIVO',
    CONSTRAINT ck_jogador_status CHECK (status IN ('ATIVO', 'INATIVO', 'BANIDO')),
    CONSTRAINT ck_jogador_email  CHECK (email LIKE '%_@_%')
);

CREATE TABLE categoria (
    id_categoria SERIAL       PRIMARY KEY,
    nome         VARCHAR(50)  NOT NULL UNIQUE,
    descricao    VARCHAR(200)
);

CREATE TABLE torneio (
    id_torneio  SERIAL       PRIMARY KEY,
    nome        VARCHAR(100) NOT NULL UNIQUE,
    data_inicio DATE         NOT NULL,
    data_fim    DATE         NOT NULL,
    CONSTRAINT ck_torneio_datas CHECK (data_fim >= data_inicio)
);

CREATE TABLE partida (
    id_partida       SERIAL       PRIMARY KEY,
    titulo           VARCHAR(100) NOT NULL,
    id_categoria     INT          NOT NULL,
    id_torneio       INT          NOT NULL,
    id_jogador       INT          NOT NULL,
    data_agendamento TIMESTAMP    NOT NULL,
    status           VARCHAR(15)  NOT NULL DEFAULT 'AGENDADA',
    data_criacao     TIMESTAMP    NOT NULL DEFAULT NOW(),
    CONSTRAINT ck_partida_status CHECK (status IN ('AGENDADA', 'EM_ANDAMENTO', 'FINALIZADA', 'CANCELADA')),
    CONSTRAINT fk_partida_categoria FOREIGN KEY (id_categoria) REFERENCES categoria (id_categoria),
    CONSTRAINT fk_partida_torneio   FOREIGN KEY (id_torneio)   REFERENCES torneio (id_torneio),
    CONSTRAINT fk_partida_jogador   FOREIGN KEY (id_jogador)   REFERENCES jogador (id_jogador),
    CONSTRAINT uq_partida_jogador_horario UNIQUE (id_jogador, data_agendamento)
);

CREATE TABLE historico_partidas (
    id_historico  SERIAL       PRIMARY KEY,
    id_partida    INT          NOT NULL,
    id_jogador    INT          NOT NULL,
    acao          VARCHAR(30)  NOT NULL,
    descricao     VARCHAR(255),
    data_registro TIMESTAMP    NOT NULL DEFAULT NOW(),
    CONSTRAINT ck_historico_acao CHECK (acao IN ('CRIACAO', 'ATUALIZACAO', 'CANCELAMENTO', 'FINALIZACAO')),
    CONSTRAINT fk_historico_partida FOREIGN KEY (id_partida)
        REFERENCES partida (id_partida) DEFERRABLE INITIALLY DEFERRED,
    CONSTRAINT fk_historico_jogador FOREIGN KEY (id_jogador) REFERENCES jogador (id_jogador)
);

CREATE OR REPLACE FUNCTION fn_buscar_jogadores(p_termo TEXT)
RETURNS TABLE (
    id_jogador INT,
    nickname   VARCHAR,
    nome       VARCHAR,
    email      VARCHAR,
    status     VARCHAR
)
LANGUAGE plpgsql
AS $$
BEGIN
    RETURN QUERY
    SELECT j.id_jogador, j.nickname, j.nome, j.email, j.status
    FROM   jogador j
    WHERE  j.nickname ILIKE '%' || p_termo || '%'
       OR  j.email    ILIKE '%' || p_termo || '%'
    ORDER  BY j.nickname;
END;
$$;

CREATE OR REPLACE FUNCTION fn_validar_partida()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
DECLARE
    v_status jogador.status%TYPE;
BEGIN
    IF NEW.id_jogador IS NULL THEN
        RAISE EXCEPTION 'A partida deve estar vinculada a um jogador.';
    END IF;

    SELECT status INTO v_status
    FROM   jogador
    WHERE  id_jogador = NEW.id_jogador;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Jogador % não encontrado.', NEW.id_jogador;
    END IF;

    IF v_status <> 'ATIVO' THEN
        RAISE EXCEPTION 'Jogador % está % e não pode ser vinculado a uma partida.',
                        NEW.id_jogador, v_status;
    END IF;

    NEW.data_criacao := NOW();

    INSERT INTO historico_partidas (id_partida, id_jogador, acao, descricao, data_registro)
    VALUES (NEW.id_partida, NEW.id_jogador, 'CRIACAO',
            'Partida "' || NEW.titulo || '" criada com status ' || NEW.status, NOW());

    RETURN NEW;
END;
$$;

CREATE TRIGGER trg_validar_partida
BEFORE INSERT ON partida
FOR EACH ROW
EXECUTE FUNCTION fn_validar_partida();

CREATE OR REPLACE VIEW vw_painel_principal AS
SELECT j.nickname           AS nickname,
       p.titulo             AS titulo_partida,
       c.nome               AS modalidade,
       p.data_agendamento   AS data_partida,
       p.status             AS status_disputa
FROM   partida   p
JOIN   jogador   j ON j.id_jogador   = p.id_jogador
JOIN   categoria c ON c.id_categoria = p.id_categoria;

CREATE OR REPLACE VIEW vw_cronograma_partidas AS
SELECT p.id_partida,
       p.titulo                                   AS titulo_partida,
       p.status                                   AS status_partida,
       p.data_agendamento,
       (p.data_agendamento::DATE - CURRENT_DATE)  AS dias_restantes,
       j.nickname                                 AS nickname_responsavel
FROM   partida p
JOIN   jogador j ON j.id_jogador = p.id_jogador
ORDER  BY p.data_agendamento ASC;

INSERT INTO jogador (nickname, nome, email, senha, status) VALUES
    ('ShadowFox', 'Carlos Eduardo Silva', 'shadowfox@email.com', 'senha123', 'ATIVO'),
    ('NovaQueen', 'Mariana Souza',        'novaqueen@email.com', 'abc12345', 'ATIVO'),
    ('IronWolf',  'Rafael Lima',          'ironwolf@email.com',  'wolf2026', 'ATIVO'),
    ('GhostByte', 'Bruno Alves',          'ghostbyte@email.com', 'ghost999', 'BANIDO'),
    ('PixelLady', 'Juliana Costa',        'pixellady@email.com', 'pixel321', 'INATIVO');

INSERT INTO categoria (nome, descricao) VALUES
    ('FPS',   'Jogos de tiro em primeira pessoa'),
    ('MOBA',  'Arena de batalha multijogador online'),
    ('Luta',  'Jogos de combate um contra um'),
    ('Corrida', 'Jogos de corrida e simulação automobilística');

INSERT INTO torneio (nome, data_inicio, data_fim) VALUES
    ('Copa SENAI de E-sports 2026',  CURRENT_DATE + 1,  CURRENT_DATE + 30),
    ('Liga Catarinense de Games',    CURRENT_DATE + 5,  CURRENT_DATE + 60),
    ('Torneio Relâmpago de Verão',   CURRENT_DATE + 10, CURRENT_DATE + 12);

INSERT INTO partida (titulo, id_categoria, id_torneio, id_jogador, data_agendamento, status) VALUES
    ('Semifinal FPS - ShadowFox vs Rivais', 1, 1, 1, NOW() + INTERVAL '3 days',  'AGENDADA'),
    ('Rodada 1 MOBA - NovaQueen',           2, 2, 2, NOW() + INTERVAL '7 days',  'AGENDADA'),
    ('Luta Final - IronWolf',               3, 3, 3, NOW() + INTERVAL '12 days', 'AGENDADA'),
    ('Qualificatória Corrida - ShadowFox',  4, 1, 1, NOW() + INTERVAL '1 day',   'EM_ANDAMENTO');

INSERT INTO historico_partidas (id_partida, id_jogador, acao, descricao) VALUES
    (1, 1, 'ATUALIZACAO', 'Horário da partida confirmado pela organização'),
    (2, 2, 'ATUALIZACAO', 'Mapa da partida definido'),
    (3, 3, 'ATUALIZACAO', 'Regras da final divulgadas');
