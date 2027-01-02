SET statement_timeout = 0;
SET lock_timeout = 0;
SET idle_in_transaction_session_timeout = 0;
SET transaction_timeout = 0;
SET client_encoding = 'UTF8';
SET standard_conforming_strings = on;
SELECT pg_catalog.set_config('search_path', '', false);
SET check_function_bodies = false;
SET xmloption = content;
SET client_min_messages = warning;
SET row_security = off;

SET default_tablespace = '';

SET default_table_access_method = heap;

--
-- Name: active_storage_attachments; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.active_storage_attachments (
    id bigint NOT NULL,
    tenant_id bigint DEFAULT (NULLIF(current_setting('xixo.tenant_id'::text, true), ''::text))::bigint NOT NULL,
    name character varying NOT NULL,
    record_type character varying NOT NULL,
    record_id bigint NOT NULL,
    blob_id bigint NOT NULL,
    created_at timestamp(6) without time zone NOT NULL
);

ALTER TABLE ONLY public.active_storage_attachments FORCE ROW LEVEL SECURITY;


--
-- Name: active_storage_attachments_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.active_storage_attachments_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: active_storage_attachments_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.active_storage_attachments_id_seq OWNED BY public.active_storage_attachments.id;


--
-- Name: active_storage_blobs; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.active_storage_blobs (
    id bigint NOT NULL,
    tenant_id bigint DEFAULT (NULLIF(current_setting('xixo.tenant_id'::text, true), ''::text))::bigint NOT NULL,
    key character varying NOT NULL,
    filename character varying NOT NULL,
    content_type character varying,
    metadata text,
    service_name character varying NOT NULL,
    byte_size bigint NOT NULL,
    checksum character varying,
    created_at timestamp(6) without time zone NOT NULL
);

ALTER TABLE ONLY public.active_storage_blobs FORCE ROW LEVEL SECURITY;


--
-- Name: active_storage_blobs_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.active_storage_blobs_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: active_storage_blobs_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.active_storage_blobs_id_seq OWNED BY public.active_storage_blobs.id;


--
-- Name: active_storage_variant_records; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.active_storage_variant_records (
    id bigint NOT NULL,
    tenant_id bigint DEFAULT (NULLIF(current_setting('xixo.tenant_id'::text, true), ''::text))::bigint NOT NULL,
    blob_id bigint NOT NULL,
    variation_digest character varying NOT NULL
);

ALTER TABLE ONLY public.active_storage_variant_records FORCE ROW LEVEL SECURITY;


--
-- Name: active_storage_variant_records_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.active_storage_variant_records_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: active_storage_variant_records_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.active_storage_variant_records_id_seq OWNED BY public.active_storage_variant_records.id;


--
-- Name: album_details; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.album_details (
    id bigint NOT NULL,
    tenant_id bigint NOT NULL,
    album_key character varying NOT NULL,
    source character varying NOT NULL,
    source_id character varying,
    title character varying,
    artist character varying,
    year integer,
    tracks jsonb DEFAULT '[]'::jsonb NOT NULL,
    cover bytea,
    cover_type character varying,
    looked_at timestamp(6) without time zone NOT NULL,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL,
    cover_looked_at timestamp(6) without time zone
);

ALTER TABLE ONLY public.album_details FORCE ROW LEVEL SECURITY;


--
-- Name: album_details_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.album_details_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: album_details_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.album_details_id_seq OWNED BY public.album_details.id;


--
-- Name: analyses; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.analyses (
    id bigint NOT NULL,
    tenant_id bigint NOT NULL,
    feed_id bigint NOT NULL,
    reference_id bigint,
    cause character varying NOT NULL,
    status character varying DEFAULT 'queued'::character varying NOT NULL,
    steps jsonb DEFAULT '{}'::jsonb NOT NULL,
    turns jsonb DEFAULT '[]'::jsonb NOT NULL,
    logs text,
    lines integer DEFAULT 0 NOT NULL,
    error character varying,
    started_at timestamp(6) without time zone,
    finished_at timestamp(6) without time zone,
    deadline timestamp(6) without time zone,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL,
    question text,
    requested_by character varying,
    about_id bigint,
    waits_for character varying,
    waits_on_id bigint
);

ALTER TABLE ONLY public.analyses FORCE ROW LEVEL SECURITY;


--
-- Name: analyses_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.analyses_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: analyses_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.analyses_id_seq OWNED BY public.analyses.id;


--
-- Name: ar_internal_metadata; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.ar_internal_metadata (
    key character varying NOT NULL,
    value character varying,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL
);


--
-- Name: audit_events; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.audit_events (
    id bigint NOT NULL,
    tenant_id bigint NOT NULL,
    actor character varying NOT NULL,
    actor_name character varying,
    via character varying,
    analysis_id bigint,
    feed_id bigint,
    told character varying,
    channel character varying NOT NULL,
    action character varying NOT NULL,
    status character varying NOT NULL,
    scope character varying,
    remote_ip character varying,
    request_id character varying,
    duration_ms integer,
    detail character varying,
    arguments jsonb DEFAULT '{}'::jsonb NOT NULL,
    created_at timestamp(6) without time zone NOT NULL
);

ALTER TABLE ONLY public.audit_events FORCE ROW LEVEL SECURITY;


--
-- Name: audit_events_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.audit_events_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: audit_events_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.audit_events_id_seq OWNED BY public.audit_events.id;


--
-- Name: direct_uploads; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.direct_uploads (
    id bigint NOT NULL,
    tenant_id bigint NOT NULL,
    resource_id bigint NOT NULL,
    token character varying NOT NULL,
    path character varying NOT NULL,
    locator_key character varying NOT NULL,
    mime character varying NOT NULL,
    size bigint NOT NULL,
    digest character varying,
    subject character varying,
    expires_at timestamp(6) without time zone NOT NULL,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL,
    upload_id character varying,
    part_size bigint
);

ALTER TABLE ONLY public.direct_uploads FORCE ROW LEVEL SECURITY;


--
-- Name: direct_uploads_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.direct_uploads_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: direct_uploads_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.direct_uploads_id_seq OWNED BY public.direct_uploads.id;


--
-- Name: episode_moments; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.episode_moments (
    id bigint NOT NULL,
    tenant_id bigint NOT NULL,
    episode_id bigint NOT NULL,
    at double precision NOT NULL,
    till double precision NOT NULL,
    words text NOT NULL
);

ALTER TABLE ONLY public.episode_moments FORCE ROW LEVEL SECURITY;


--
-- Name: episode_moments_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.episode_moments_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: episode_moments_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.episode_moments_id_seq OWNED BY public.episode_moments.id;


--
-- Name: episodes; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.episodes (
    id bigint NOT NULL,
    tenant_id bigint NOT NULL,
    podcast_id bigint NOT NULL,
    feed_id bigint,
    guid_digest character varying NOT NULL,
    title character varying NOT NULL,
    description text,
    audio_url text NOT NULL,
    mime character varying,
    seconds double precision,
    published_at timestamp(6) without time zone,
    requested_at timestamp(6) without time zone,
    error character varying,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL,
    transcript_url text,
    transcript_mime character varying,
    chapters_url text,
    chapters jsonb DEFAULT '[]'::jsonb NOT NULL,
    ads jsonb DEFAULT '[]'::jsonb NOT NULL,
    gist text,
    heard_by character varying,
    read_at timestamp(6) without time zone,
    read_tried_at timestamp(6) without time zone,
    read_tries integer DEFAULT 0 NOT NULL
);

ALTER TABLE ONLY public.episodes FORCE ROW LEVEL SECURITY;


--
-- Name: episodes_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.episodes_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: episodes_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.episodes_id_seq OWNED BY public.episodes.id;


--
-- Name: feed_edges; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.feed_edges (
    id bigint NOT NULL,
    tenant_id bigint NOT NULL,
    a_id bigint NOT NULL,
    b_id bigint NOT NULL,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL,
    inferred boolean DEFAULT false NOT NULL,
    CONSTRAINT feed_edges_are_canonical CHECK ((a_id < b_id))
);

ALTER TABLE ONLY public.feed_edges FORCE ROW LEVEL SECURITY;


--
-- Name: feed_edges_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.feed_edges_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: feed_edges_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.feed_edges_id_seq OWNED BY public.feed_edges.id;


--
-- Name: feed_references; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.feed_references (
    id bigint NOT NULL,
    tenant_id bigint NOT NULL,
    feed_id bigint NOT NULL,
    resource_id bigint NOT NULL,
    role character varying DEFAULT 'original'::character varying NOT NULL,
    locator jsonb DEFAULT '{}'::jsonb NOT NULL,
    locator_key character varying,
    mime character varying,
    size bigint,
    digest character varying,
    version character varying,
    source_version character varying,
    changed_at timestamp(6) without time zone,
    analyzed_at timestamp(6) without time zone,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL,
    seen_at timestamp(6) without time zone,
    gone_at timestamp(6) without time zone,
    kept_apart boolean DEFAULT false NOT NULL,
    prior_digest character varying
);

ALTER TABLE ONLY public.feed_references FORCE ROW LEVEL SECURITY;


--
-- Name: feed_references_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.feed_references_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: feed_references_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.feed_references_id_seq OWNED BY public.feed_references.id;


--
-- Name: feeds; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.feeds (
    id bigint NOT NULL,
    tenant_id bigint NOT NULL,
    type character varying NOT NULL,
    key character varying NOT NULL,
    title character varying,
    note text,
    parent_id bigint,
    origin character varying DEFAULT 'resource'::character varying NOT NULL,
    embedding double precision[],
    embedded_digest character varying,
    embedded_at timestamp(6) without time zone,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL,
    timeout integer,
    expires_at timestamp(6) without time zone,
    passages_digest character varying,
    readers character varying[],
    view jsonb,
    space_id bigint,
    session character varying,
    sent_at timestamp(6) without time zone,
    thread_ids character varying[],
    sender character varying,
    sender_name character varying,
    bulk boolean
);

ALTER TABLE ONLY public.feeds FORCE ROW LEVEL SECURITY;


--
-- Name: feeds_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.feeds_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: feeds_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.feeds_id_seq OWNED BY public.feeds.id;


--
-- Name: founding_invites; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.founding_invites (
    id bigint NOT NULL,
    digest character varying NOT NULL,
    note character varying,
    expires_at timestamp(6) without time zone,
    redeemed_at timestamp(6) without time zone,
    redeemed_by character varying,
    subdomain character varying,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL
);


--
-- Name: founding_invites_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.founding_invites_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: founding_invites_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.founding_invites_id_seq OWNED BY public.founding_invites.id;


--
-- Name: gates; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.gates (
    id bigint NOT NULL,
    tenant_id bigint NOT NULL,
    key character varying NOT NULL,
    reference_type character varying,
    reference_id bigint,
    enabled boolean DEFAULT true NOT NULL,
    live boolean DEFAULT true NOT NULL,
    note character varying,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL
);

ALTER TABLE ONLY public.gates FORCE ROW LEVEL SECURITY;


--
-- Name: gates_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.gates_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: gates_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.gates_id_seq OWNED BY public.gates.id;


--
-- Name: link_chunks; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.link_chunks (
    id bigint NOT NULL,
    tenant_id bigint NOT NULL,
    link_exchange_id bigint NOT NULL,
    seq integer NOT NULL,
    bytes bytea NOT NULL,
    created_at timestamp(6) without time zone NOT NULL
);

ALTER TABLE ONLY public.link_chunks FORCE ROW LEVEL SECURITY;


--
-- Name: link_chunks_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.link_chunks_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: link_chunks_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.link_chunks_id_seq OWNED BY public.link_chunks.id;


--
-- Name: link_exchanges; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.link_exchanges (
    id bigint NOT NULL,
    tenant_id bigint NOT NULL,
    resource_id bigint NOT NULL,
    parent_id bigint,
    request uuid NOT NULL,
    verb character varying NOT NULL,
    status character varying DEFAULT 'asked'::character varying NOT NULL,
    result jsonb,
    error character varying,
    received bigint DEFAULT 0 NOT NULL,
    answered_at timestamp(6) without time zone,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL,
    expected bigint,
    sent bigint DEFAULT 0 NOT NULL,
    sent_seq integer DEFAULT 0 NOT NULL,
    blob_id bigint,
    started_at timestamp(6) without time zone
);

ALTER TABLE ONLY public.link_exchanges FORCE ROW LEVEL SECURITY;


--
-- Name: link_exchanges_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.link_exchanges_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: link_exchanges_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.link_exchanges_id_seq OWNED BY public.link_exchanges.id;


--
-- Name: link_requests; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.link_requests (
    id bigint NOT NULL,
    tenant_id bigint NOT NULL,
    resource_id bigint,
    device_digest character varying NOT NULL,
    user_code character varying NOT NULL,
    status character varying DEFAULT 'pending'::character varying NOT NULL,
    hostname character varying NOT NULL,
    os character varying,
    arch character varying,
    folders jsonb DEFAULT '[]'::jsonb NOT NULL,
    writable jsonb DEFAULT '[]'::jsonb NOT NULL,
    remote_ip character varying,
    enrollment_token text,
    decided_by character varying,
    decided_at timestamp(6) without time zone,
    polled_at timestamp(6) without time zone,
    expires_at timestamp(6) without time zone NOT NULL,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL,
    details jsonb DEFAULT '{}'::jsonb NOT NULL
);

ALTER TABLE ONLY public.link_requests FORCE ROW LEVEL SECURITY;


--
-- Name: link_requests_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.link_requests_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: link_requests_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.link_requests_id_seq OWNED BY public.link_requests.id;


--
-- Name: link_rollouts; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.link_rollouts (
    id bigint NOT NULL,
    tenant_id bigint NOT NULL,
    release character varying NOT NULL,
    version character varying,
    serial bigint,
    protocol integer,
    phase character varying DEFAULT 'waiting_for_server'::character varying NOT NULL,
    first_machines jsonb DEFAULT '{}'::jsonb NOT NULL,
    started_at timestamp(6) without time zone NOT NULL,
    phase_at timestamp(6) without time zone NOT NULL,
    held_reason text,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL
);

ALTER TABLE ONLY public.link_rollouts FORCE ROW LEVEL SECURITY;


--
-- Name: link_rollouts_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.link_rollouts_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: link_rollouts_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.link_rollouts_id_seq OWNED BY public.link_rollouts.id;


--
-- Name: listens; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.listens (
    id bigint NOT NULL,
    tenant_id bigint NOT NULL,
    episode_id bigint NOT NULL,
    subject character varying NOT NULL,
    seconds double precision DEFAULT 0.0 NOT NULL,
    finished_at timestamp(6) without time zone,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL,
    added_at timestamp(6) without time zone
);

ALTER TABLE ONLY public.listens FORCE ROW LEVEL SECURITY;


--
-- Name: listens_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.listens_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: listens_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.listens_id_seq OWNED BY public.listens.id;


--
-- Name: masks_connections; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.masks_connections (
    id bigint NOT NULL,
    client_id character varying,
    client_secret text,
    registration_access_token text,
    registration_client_uri character varying,
    connected_at timestamp(6) without time zone,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL
);


--
-- Name: masks_connections_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.masks_connections_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: masks_connections_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.masks_connections_id_seq OWNED BY public.masks_connections.id;


--
-- Name: measures; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.measures (
    id bigint NOT NULL,
    tenant_id bigint NOT NULL,
    name character varying NOT NULL,
    label character varying DEFAULT ''::character varying NOT NULL,
    hour timestamp(6) without time zone NOT NULL,
    value double precision NOT NULL
);

ALTER TABLE ONLY public.measures FORCE ROW LEVEL SECURITY;


--
-- Name: measures_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.measures_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: measures_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.measures_id_seq OWNED BY public.measures.id;


--
-- Name: moves; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.moves (
    id bigint NOT NULL,
    tenant_id bigint NOT NULL,
    run_id bigint NOT NULL,
    source_id bigint NOT NULL,
    destination_id bigint NOT NULL,
    feed_id bigint,
    path character varying NOT NULL,
    target character varying NOT NULL,
    size bigint NOT NULL,
    modified_at timestamp(6) without time zone,
    status character varying DEFAULT 'waiting'::character varying NOT NULL,
    sha256 character varying,
    error character varying,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL
);

ALTER TABLE ONLY public.moves FORCE ROW LEVEL SECURITY;


--
-- Name: moves_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.moves_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: moves_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.moves_id_seq OWNED BY public.moves.id;


--
-- Name: passages; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.passages (
    id bigint NOT NULL,
    tenant_id bigint NOT NULL,
    feed_id bigint NOT NULL,
    "position" integer NOT NULL,
    starts_at integer NOT NULL,
    ends_at integer NOT NULL,
    text text NOT NULL,
    embedding double precision[],
    embedded_at timestamp(6) without time zone,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL
);

ALTER TABLE ONLY public.passages FORCE ROW LEVEL SECURITY;


--
-- Name: passages_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.passages_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: passages_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.passages_id_seq OWNED BY public.passages.id;


--
-- Name: plays; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.plays (
    id bigint NOT NULL,
    tenant_id bigint NOT NULL,
    subject character varying NOT NULL,
    key character varying NOT NULL,
    feed_id bigint,
    episode_id bigint,
    started_at timestamp(6) without time zone NOT NULL,
    seconds double precision DEFAULT 0.0 NOT NULL,
    finished boolean DEFAULT false NOT NULL,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL
);

ALTER TABLE ONLY public.plays FORCE ROW LEVEL SECURITY;


--
-- Name: plays_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.plays_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: plays_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.plays_id_seq OWNED BY public.plays.id;


--
-- Name: podcasts; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.podcasts (
    id bigint NOT NULL,
    tenant_id bigint NOT NULL,
    url text NOT NULL,
    url_digest character varying NOT NULL,
    title character varying NOT NULL,
    author character varying,
    description text,
    website character varying,
    art_source text,
    art bytea,
    art_at timestamp(6) without time zone,
    followed_at timestamp(6) without time zone,
    checked_at timestamp(6) without time zone,
    next_check_at timestamp(6) without time zone,
    error character varying,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL
);

ALTER TABLE ONLY public.podcasts FORCE ROW LEVEL SECURITY;


--
-- Name: podcasts_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.podcasts_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: podcasts_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.podcasts_id_seq OWNED BY public.podcasts.id;


--
-- Name: problems; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.problems (
    id bigint NOT NULL,
    tenant_id bigint NOT NULL,
    signature character varying NOT NULL,
    kind character varying NOT NULL,
    error_class character varying,
    message character varying,
    place character varying,
    source character varying,
    version character varying,
    ids jsonb DEFAULT '{}'::jsonb NOT NULL,
    times integer DEFAULT 0 NOT NULL,
    title character varying,
    cause character varying,
    advice character varying,
    explained_by character varying,
    explained_at timestamp(6) without time zone,
    explain_tries integer DEFAULT 0 NOT NULL,
    explain_tried_at timestamp(6) without time zone,
    first_at timestamp(6) without time zone NOT NULL,
    last_at timestamp(6) without time zone NOT NULL,
    closed_at timestamp(6) without time zone,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL,
    app character varying,
    screen character varying,
    platform character varying,
    stack jsonb DEFAULT '[]'::jsonb NOT NULL
);

ALTER TABLE ONLY public.problems FORCE ROW LEVEL SECURITY;


--
-- Name: problems_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.problems_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: problems_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.problems_id_seq OWNED BY public.problems.id;


--
-- Name: proof_marks; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.proof_marks (
    digest character varying NOT NULL,
    expires_at timestamp(6) without time zone NOT NULL
);


--
-- Name: proposals; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.proposals (
    id bigint NOT NULL,
    tenant_id bigint NOT NULL,
    space_id bigint NOT NULL,
    feed_id bigint NOT NULL,
    analysis_id bigint,
    run_id bigint,
    from_resource_id bigint,
    from_path character varying,
    "into" character varying DEFAULT ''::character varying NOT NULL,
    reason character varying DEFAULT ''::character varying NOT NULL,
    status character varying DEFAULT 'proposed'::character varying NOT NULL,
    decided_by character varying,
    decided_at timestamp(6) without time zone,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL,
    size bigint,
    kind character varying DEFAULT 'move'::character varying NOT NULL,
    twin_path character varying,
    undo_run_id bigint,
    undone_at timestamp(6) without time zone,
    undo_error character varying,
    sure boolean DEFAULT false NOT NULL
);

ALTER TABLE ONLY public.proposals FORCE ROW LEVEL SECURITY;


--
-- Name: proposals_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.proposals_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: proposals_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.proposals_id_seq OWNED BY public.proposals.id;


--
-- Name: resource_blobs; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.resource_blobs (
    id bigint NOT NULL,
    tenant_id bigint NOT NULL,
    resource_id bigint NOT NULL,
    key character varying NOT NULL,
    content_type character varying,
    bytes bytea NOT NULL,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL
);

ALTER TABLE ONLY public.resource_blobs FORCE ROW LEVEL SECURITY;


--
-- Name: resource_blobs_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.resource_blobs_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: resource_blobs_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.resource_blobs_id_seq OWNED BY public.resource_blobs.id;


--
-- Name: resources; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.resources (
    id bigint NOT NULL,
    tenant_id bigint NOT NULL,
    type character varying NOT NULL,
    key character varying NOT NULL,
    name character varying,
    details jsonb DEFAULT '{}'::jsonb NOT NULL,
    credentials text,
    archived_at timestamp(6) without time zone,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL,
    sync_interval integer,
    next_sync_at timestamp(6) without time zone,
    sync_started_at timestamp(6) without time zone,
    synced_at timestamp(6) without time zone,
    checked_at timestamp(6) without time zone,
    check_error character varying,
    default_storage boolean DEFAULT false NOT NULL,
    default_inference boolean DEFAULT false NOT NULL,
    via_id bigint,
    serving jsonb DEFAULT '{}'::jsonb NOT NULL,
    connected_by character varying,
    needs_connect_at timestamp(6) without time zone,
    owner_subject character varying,
    sync_state jsonb DEFAULT '{}'::jsonb NOT NULL,
    walked_at timestamp(6) without time zone,
    probing_since timestamp(6) without time zone,
    offline_host character varying,
    offline_last_seen_at timestamp(6) without time zone,
    for_operators boolean DEFAULT false NOT NULL,
    default_large_files boolean DEFAULT false NOT NULL,
    locked boolean DEFAULT false NOT NULL,
    byte_limit bigint
);

ALTER TABLE ONLY public.resources FORCE ROW LEVEL SECURITY;


--
-- Name: resources_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.resources_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: resources_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.resources_id_seq OWNED BY public.resources.id;


--
-- Name: runs; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.runs (
    id bigint NOT NULL,
    tenant_id bigint NOT NULL,
    resource_id bigint,
    kind character varying NOT NULL,
    status character varying DEFAULT 'queued'::character varying NOT NULL,
    selector jsonb DEFAULT '{}'::jsonb NOT NULL,
    processed integer DEFAULT 0 NOT NULL,
    started_at timestamp(6) without time zone,
    finished_at timestamp(6) without time zone,
    deadline timestamp(6) without time zone,
    error character varying,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL,
    logs text,
    lines integer DEFAULT 0 NOT NULL
);

ALTER TABLE ONLY public.runs FORCE ROW LEVEL SECURITY;


--
-- Name: runs_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.runs_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: runs_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.runs_id_seq OWNED BY public.runs.id;


--
-- Name: schedules; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.schedules (
    id bigint NOT NULL,
    tenant_id bigint NOT NULL,
    feed_id bigint NOT NULL,
    prompt text NOT NULL,
    turns integer,
    "interval" integer,
    paused_at timestamp(6) without time zone,
    next_run_at timestamp(6) without time zone,
    ran_at timestamp(6) without time zone,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL,
    speaks_for character varying,
    organizes boolean DEFAULT false NOT NULL,
    moves_per_run integer,
    bytes_per_run bigint,
    sources jsonb DEFAULT '[]'::jsonb NOT NULL,
    arrived jsonb DEFAULT '[]'::jsonb NOT NULL,
    arrivals_noticed_at timestamp(6) without time zone,
    layout character varying DEFAULT ''::character varying NOT NULL,
    runs_on_id bigint
);

ALTER TABLE ONLY public.schedules FORCE ROW LEVEL SECURITY;


--
-- Name: schedules_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.schedules_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: schedules_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.schedules_id_seq OWNED BY public.schedules.id;


--
-- Name: schema_migrations; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.schema_migrations (
    version character varying NOT NULL
);


--
-- Name: settings; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.settings (
    id bigint NOT NULL,
    tenant_id bigint NOT NULL,
    subject character varying,
    key character varying NOT NULL,
    value jsonb,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL
);

ALTER TABLE ONLY public.settings FORCE ROW LEVEL SECURITY;


--
-- Name: settings_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.settings_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: settings_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.settings_id_seq OWNED BY public.settings.id;


--
-- Name: tallies; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.tallies (
    id bigint NOT NULL,
    tenant_id bigint NOT NULL,
    day date NOT NULL,
    name character varying NOT NULL,
    count bigint DEFAULT 0 NOT NULL,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL
);

ALTER TABLE ONLY public.tallies FORCE ROW LEVEL SECURITY;


--
-- Name: tallies_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.tallies_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: tallies_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.tallies_id_seq OWNED BY public.tallies.id;


--
-- Name: tenants; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.tenants (
    id bigint NOT NULL,
    subdomain character varying NOT NULL,
    name character varying NOT NULL,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL,
    client_id character varying,
    client_secret text,
    registration_access_token text,
    registration_client_uri character varying,
    connected_at timestamp(6) without time zone,
    administered_at timestamp(6) without time zone,
    defaults_offered jsonb DEFAULT '[]'::jsonb NOT NULL,
    closing_at timestamp(6) without time zone
);


--
-- Name: tenants_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.tenants_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: tenants_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.tenants_id_seq OWNED BY public.tenants.id;


--
-- Name: todo_lists; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.todo_lists (
    id bigint NOT NULL,
    tenant_id bigint NOT NULL,
    title character varying NOT NULL,
    readers character varying[],
    inbox boolean DEFAULT false NOT NULL,
    made_by character varying DEFAULT 'person'::character varying NOT NULL,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL
);

ALTER TABLE ONLY public.todo_lists FORCE ROW LEVEL SECURITY;


--
-- Name: todo_lists_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.todo_lists_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: todo_lists_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.todo_lists_id_seq OWNED BY public.todo_lists.id;


--
-- Name: todos; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.todos (
    id bigint NOT NULL,
    tenant_id bigint NOT NULL,
    todo_list_id bigint NOT NULL,
    feed_id bigint,
    text character varying NOT NULL,
    due_on date,
    "position" integer DEFAULT 0 NOT NULL,
    done_at timestamp(6) without time zone,
    made_by character varying DEFAULT 'person'::character varying NOT NULL,
    done_by character varying,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL
);

ALTER TABLE ONLY public.todos FORCE ROW LEVEL SECURITY;


--
-- Name: todos_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.todos_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: todos_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.todos_id_seq OWNED BY public.todos.id;


--
-- Name: tracks; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.tracks (
    id bigint NOT NULL,
    tenant_id bigint NOT NULL,
    feed_id bigint NOT NULL,
    title character varying NOT NULL,
    artist character varying,
    album character varying,
    album_artist character varying,
    album_key character varying,
    number integer,
    disc integer,
    year integer,
    genre character varying,
    seconds double precision,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL
);

ALTER TABLE ONLY public.tracks FORCE ROW LEVEL SECURITY;


--
-- Name: tracks_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.tracks_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: tracks_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.tracks_id_seq OWNED BY public.tracks.id;


--
-- Name: update_checks; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.update_checks (
    id bigint NOT NULL,
    tenant_id bigint NOT NULL,
    version character varying NOT NULL,
    checks jsonb DEFAULT '[]'::jsonb NOT NULL,
    started_at timestamp(6) without time zone NOT NULL,
    finished_at timestamp(6) without time zone,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL
);

ALTER TABLE ONLY public.update_checks FORCE ROW LEVEL SECURITY;


--
-- Name: update_checks_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.update_checks_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: update_checks_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.update_checks_id_seq OWNED BY public.update_checks.id;


--
-- Name: video_details; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.video_details (
    id bigint NOT NULL,
    tenant_id bigint NOT NULL,
    key character varying NOT NULL,
    kind character varying NOT NULL,
    source character varying NOT NULL,
    source_id character varying,
    title character varying,
    year integer,
    summary text,
    genres jsonb DEFAULT '[]'::jsonb NOT NULL,
    "cast" jsonb DEFAULT '[]'::jsonb NOT NULL,
    directors jsonb DEFAULT '[]'::jsonb NOT NULL,
    runtime integer,
    episodes jsonb DEFAULT '[]'::jsonb NOT NULL,
    poster bytea,
    poster_type character varying,
    looked_at timestamp(6) without time zone NOT NULL,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL
);

ALTER TABLE ONLY public.video_details FORCE ROW LEVEL SECURITY;


--
-- Name: video_details_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.video_details_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: video_details_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.video_details_id_seq OWNED BY public.video_details.id;


--
-- Name: videos; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.videos (
    id bigint NOT NULL,
    tenant_id bigint NOT NULL,
    feed_id bigint NOT NULL,
    kind character varying NOT NULL,
    name character varying NOT NULL,
    year integer,
    country character varying,
    season integer,
    episode integer,
    episode_title character varying,
    detail_key character varying NOT NULL,
    seconds double precision,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL
);

ALTER TABLE ONLY public.videos FORCE ROW LEVEL SECURITY;


--
-- Name: videos_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.videos_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: videos_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.videos_id_seq OWNED BY public.videos.id;


--
-- Name: watches; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.watches (
    id bigint NOT NULL,
    tenant_id bigint NOT NULL,
    feed_id bigint NOT NULL,
    subject character varying NOT NULL,
    seconds double precision DEFAULT 0.0 NOT NULL,
    length double precision,
    finished_at timestamp(6) without time zone,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL
);

ALTER TABLE ONLY public.watches FORCE ROW LEVEL SECURITY;


--
-- Name: watches_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.watches_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: watches_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.watches_id_seq OWNED BY public.watches.id;


--
-- Name: active_storage_attachments id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.active_storage_attachments ALTER COLUMN id SET DEFAULT nextval('public.active_storage_attachments_id_seq'::regclass);


--
-- Name: active_storage_blobs id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.active_storage_blobs ALTER COLUMN id SET DEFAULT nextval('public.active_storage_blobs_id_seq'::regclass);


--
-- Name: active_storage_variant_records id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.active_storage_variant_records ALTER COLUMN id SET DEFAULT nextval('public.active_storage_variant_records_id_seq'::regclass);


--
-- Name: album_details id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.album_details ALTER COLUMN id SET DEFAULT nextval('public.album_details_id_seq'::regclass);


--
-- Name: analyses id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.analyses ALTER COLUMN id SET DEFAULT nextval('public.analyses_id_seq'::regclass);


--
-- Name: audit_events id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.audit_events ALTER COLUMN id SET DEFAULT nextval('public.audit_events_id_seq'::regclass);


--
-- Name: direct_uploads id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.direct_uploads ALTER COLUMN id SET DEFAULT nextval('public.direct_uploads_id_seq'::regclass);


--
-- Name: episode_moments id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.episode_moments ALTER COLUMN id SET DEFAULT nextval('public.episode_moments_id_seq'::regclass);


--
-- Name: episodes id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.episodes ALTER COLUMN id SET DEFAULT nextval('public.episodes_id_seq'::regclass);


--
-- Name: feed_edges id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.feed_edges ALTER COLUMN id SET DEFAULT nextval('public.feed_edges_id_seq'::regclass);


--
-- Name: feed_references id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.feed_references ALTER COLUMN id SET DEFAULT nextval('public.feed_references_id_seq'::regclass);


--
-- Name: feeds id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.feeds ALTER COLUMN id SET DEFAULT nextval('public.feeds_id_seq'::regclass);


--
-- Name: founding_invites id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.founding_invites ALTER COLUMN id SET DEFAULT nextval('public.founding_invites_id_seq'::regclass);


--
-- Name: gates id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.gates ALTER COLUMN id SET DEFAULT nextval('public.gates_id_seq'::regclass);


--
-- Name: link_chunks id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.link_chunks ALTER COLUMN id SET DEFAULT nextval('public.link_chunks_id_seq'::regclass);


--
-- Name: link_exchanges id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.link_exchanges ALTER COLUMN id SET DEFAULT nextval('public.link_exchanges_id_seq'::regclass);


--
-- Name: link_requests id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.link_requests ALTER COLUMN id SET DEFAULT nextval('public.link_requests_id_seq'::regclass);


--
-- Name: link_rollouts id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.link_rollouts ALTER COLUMN id SET DEFAULT nextval('public.link_rollouts_id_seq'::regclass);


--
-- Name: listens id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.listens ALTER COLUMN id SET DEFAULT nextval('public.listens_id_seq'::regclass);


--
-- Name: masks_connections id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.masks_connections ALTER COLUMN id SET DEFAULT nextval('public.masks_connections_id_seq'::regclass);


--
-- Name: measures id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.measures ALTER COLUMN id SET DEFAULT nextval('public.measures_id_seq'::regclass);


--
-- Name: moves id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.moves ALTER COLUMN id SET DEFAULT nextval('public.moves_id_seq'::regclass);


--
-- Name: passages id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.passages ALTER COLUMN id SET DEFAULT nextval('public.passages_id_seq'::regclass);


--
-- Name: plays id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.plays ALTER COLUMN id SET DEFAULT nextval('public.plays_id_seq'::regclass);


--
-- Name: podcasts id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.podcasts ALTER COLUMN id SET DEFAULT nextval('public.podcasts_id_seq'::regclass);


--
-- Name: problems id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.problems ALTER COLUMN id SET DEFAULT nextval('public.problems_id_seq'::regclass);


--
-- Name: proposals id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.proposals ALTER COLUMN id SET DEFAULT nextval('public.proposals_id_seq'::regclass);


--
-- Name: resource_blobs id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.resource_blobs ALTER COLUMN id SET DEFAULT nextval('public.resource_blobs_id_seq'::regclass);


--
-- Name: resources id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.resources ALTER COLUMN id SET DEFAULT nextval('public.resources_id_seq'::regclass);


--
-- Name: runs id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.runs ALTER COLUMN id SET DEFAULT nextval('public.runs_id_seq'::regclass);


--
-- Name: schedules id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.schedules ALTER COLUMN id SET DEFAULT nextval('public.schedules_id_seq'::regclass);


--
-- Name: settings id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.settings ALTER COLUMN id SET DEFAULT nextval('public.settings_id_seq'::regclass);


--
-- Name: tallies id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.tallies ALTER COLUMN id SET DEFAULT nextval('public.tallies_id_seq'::regclass);


--
-- Name: tenants id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.tenants ALTER COLUMN id SET DEFAULT nextval('public.tenants_id_seq'::regclass);


--
-- Name: todo_lists id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.todo_lists ALTER COLUMN id SET DEFAULT nextval('public.todo_lists_id_seq'::regclass);


--
-- Name: todos id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.todos ALTER COLUMN id SET DEFAULT nextval('public.todos_id_seq'::regclass);


--
-- Name: tracks id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.tracks ALTER COLUMN id SET DEFAULT nextval('public.tracks_id_seq'::regclass);


--
-- Name: update_checks id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.update_checks ALTER COLUMN id SET DEFAULT nextval('public.update_checks_id_seq'::regclass);


--
-- Name: video_details id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.video_details ALTER COLUMN id SET DEFAULT nextval('public.video_details_id_seq'::regclass);


--
-- Name: videos id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.videos ALTER COLUMN id SET DEFAULT nextval('public.videos_id_seq'::regclass);


--
-- Name: watches id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.watches ALTER COLUMN id SET DEFAULT nextval('public.watches_id_seq'::regclass);


--
-- Name: active_storage_attachments active_storage_attachments_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.active_storage_attachments
    ADD CONSTRAINT active_storage_attachments_pkey PRIMARY KEY (id);


--
-- Name: active_storage_blobs active_storage_blobs_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.active_storage_blobs
    ADD CONSTRAINT active_storage_blobs_pkey PRIMARY KEY (id);


--
-- Name: active_storage_variant_records active_storage_variant_records_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.active_storage_variant_records
    ADD CONSTRAINT active_storage_variant_records_pkey PRIMARY KEY (id);


--
-- Name: album_details album_details_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.album_details
    ADD CONSTRAINT album_details_pkey PRIMARY KEY (id);


--
-- Name: analyses analyses_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.analyses
    ADD CONSTRAINT analyses_pkey PRIMARY KEY (id);


--
-- Name: ar_internal_metadata ar_internal_metadata_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.ar_internal_metadata
    ADD CONSTRAINT ar_internal_metadata_pkey PRIMARY KEY (key);


--
-- Name: audit_events audit_events_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.audit_events
    ADD CONSTRAINT audit_events_pkey PRIMARY KEY (id);


--
-- Name: direct_uploads direct_uploads_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.direct_uploads
    ADD CONSTRAINT direct_uploads_pkey PRIMARY KEY (id);


--
-- Name: episode_moments episode_moments_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.episode_moments
    ADD CONSTRAINT episode_moments_pkey PRIMARY KEY (id);


--
-- Name: episodes episodes_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.episodes
    ADD CONSTRAINT episodes_pkey PRIMARY KEY (id);


--
-- Name: feed_edges feed_edges_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.feed_edges
    ADD CONSTRAINT feed_edges_pkey PRIMARY KEY (id);


--
-- Name: feed_references feed_references_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.feed_references
    ADD CONSTRAINT feed_references_pkey PRIMARY KEY (id);


--
-- Name: feeds feeds_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.feeds
    ADD CONSTRAINT feeds_pkey PRIMARY KEY (id);


--
-- Name: founding_invites founding_invites_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.founding_invites
    ADD CONSTRAINT founding_invites_pkey PRIMARY KEY (id);


--
-- Name: gates gates_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.gates
    ADD CONSTRAINT gates_pkey PRIMARY KEY (id);


--
-- Name: link_chunks link_chunks_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.link_chunks
    ADD CONSTRAINT link_chunks_pkey PRIMARY KEY (id);


--
-- Name: link_exchanges link_exchanges_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.link_exchanges
    ADD CONSTRAINT link_exchanges_pkey PRIMARY KEY (id);


--
-- Name: link_requests link_requests_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.link_requests
    ADD CONSTRAINT link_requests_pkey PRIMARY KEY (id);


--
-- Name: link_rollouts link_rollouts_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.link_rollouts
    ADD CONSTRAINT link_rollouts_pkey PRIMARY KEY (id);


--
-- Name: listens listens_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.listens
    ADD CONSTRAINT listens_pkey PRIMARY KEY (id);


--
-- Name: masks_connections masks_connections_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.masks_connections
    ADD CONSTRAINT masks_connections_pkey PRIMARY KEY (id);


--
-- Name: measures measures_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.measures
    ADD CONSTRAINT measures_pkey PRIMARY KEY (id);


--
-- Name: moves moves_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.moves
    ADD CONSTRAINT moves_pkey PRIMARY KEY (id);


--
-- Name: passages passages_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.passages
    ADD CONSTRAINT passages_pkey PRIMARY KEY (id);


--
-- Name: plays plays_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.plays
    ADD CONSTRAINT plays_pkey PRIMARY KEY (id);


--
-- Name: podcasts podcasts_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.podcasts
    ADD CONSTRAINT podcasts_pkey PRIMARY KEY (id);


--
-- Name: problems problems_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.problems
    ADD CONSTRAINT problems_pkey PRIMARY KEY (id);


--
-- Name: proof_marks proof_marks_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.proof_marks
    ADD CONSTRAINT proof_marks_pkey PRIMARY KEY (digest);


--
-- Name: proposals proposals_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.proposals
    ADD CONSTRAINT proposals_pkey PRIMARY KEY (id);


--
-- Name: resource_blobs resource_blobs_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.resource_blobs
    ADD CONSTRAINT resource_blobs_pkey PRIMARY KEY (id);


--
-- Name: resources resources_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.resources
    ADD CONSTRAINT resources_pkey PRIMARY KEY (id);


--
-- Name: runs runs_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.runs
    ADD CONSTRAINT runs_pkey PRIMARY KEY (id);


--
-- Name: schedules schedules_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.schedules
    ADD CONSTRAINT schedules_pkey PRIMARY KEY (id);


--
-- Name: schema_migrations schema_migrations_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.schema_migrations
    ADD CONSTRAINT schema_migrations_pkey PRIMARY KEY (version);


--
-- Name: settings settings_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.settings
    ADD CONSTRAINT settings_pkey PRIMARY KEY (id);


--
-- Name: tallies tallies_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.tallies
    ADD CONSTRAINT tallies_pkey PRIMARY KEY (id);


--
-- Name: tenants tenants_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.tenants
    ADD CONSTRAINT tenants_pkey PRIMARY KEY (id);


--
-- Name: todo_lists todo_lists_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.todo_lists
    ADD CONSTRAINT todo_lists_pkey PRIMARY KEY (id);


--
-- Name: todos todos_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.todos
    ADD CONSTRAINT todos_pkey PRIMARY KEY (id);


--
-- Name: tracks tracks_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.tracks
    ADD CONSTRAINT tracks_pkey PRIMARY KEY (id);


--
-- Name: update_checks update_checks_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.update_checks
    ADD CONSTRAINT update_checks_pkey PRIMARY KEY (id);


--
-- Name: video_details video_details_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.video_details
    ADD CONSTRAINT video_details_pkey PRIMARY KEY (id);


--
-- Name: videos videos_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.videos
    ADD CONSTRAINT videos_pkey PRIMARY KEY (id);


--
-- Name: watches watches_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.watches
    ADD CONSTRAINT watches_pkey PRIMARY KEY (id);


--
-- Name: index_active_storage_attachments_on_blob_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_active_storage_attachments_on_blob_id ON public.active_storage_attachments USING btree (blob_id);


--
-- Name: index_active_storage_attachments_on_tenant_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_active_storage_attachments_on_tenant_id ON public.active_storage_attachments USING btree (tenant_id);


--
-- Name: index_active_storage_attachments_uniqueness; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_active_storage_attachments_uniqueness ON public.active_storage_attachments USING btree (record_type, record_id, name, blob_id);


--
-- Name: index_active_storage_blobs_on_digest; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_active_storage_blobs_on_digest ON public.active_storage_blobs USING btree ((((metadata)::jsonb ->> 'digest'::text))) WHERE (((metadata)::jsonb ->> 'digest'::text) IS NOT NULL);


--
-- Name: index_active_storage_blobs_on_key; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_active_storage_blobs_on_key ON public.active_storage_blobs USING btree (key);


--
-- Name: index_active_storage_blobs_on_tenant_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_active_storage_blobs_on_tenant_id ON public.active_storage_blobs USING btree (tenant_id);


--
-- Name: index_active_storage_variant_records_on_tenant_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_active_storage_variant_records_on_tenant_id ON public.active_storage_variant_records USING btree (tenant_id);


--
-- Name: index_active_storage_variant_records_uniqueness; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_active_storage_variant_records_uniqueness ON public.active_storage_variant_records USING btree (blob_id, variation_digest);


--
-- Name: index_album_details_on_tenant_id_and_album_key; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_album_details_on_tenant_id_and_album_key ON public.album_details USING btree (tenant_id, album_key);


--
-- Name: index_analyses_asked; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_analyses_asked ON public.analyses USING btree (tenant_id, feed_id) WHERE ((cause)::text = 'ask'::text);


--
-- Name: index_analyses_on_about_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_analyses_on_about_id ON public.analyses USING btree (about_id);


--
-- Name: index_analyses_on_feed_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_analyses_on_feed_id ON public.analyses USING btree (feed_id);


--
-- Name: index_analyses_on_reference_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_analyses_on_reference_id ON public.analyses USING btree (reference_id);


--
-- Name: index_analyses_on_tenant_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_analyses_on_tenant_id ON public.analyses USING btree (tenant_id);


--
-- Name: index_analyses_on_tenant_id_and_feed_id_and_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_analyses_on_tenant_id_and_feed_id_and_id ON public.analyses USING btree (tenant_id, feed_id, id);


--
-- Name: index_analyses_on_tenant_id_and_finished_at; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_analyses_on_tenant_id_and_finished_at ON public.analyses USING btree (tenant_id, finished_at);


--
-- Name: index_analyses_on_tenant_id_and_status; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_analyses_on_tenant_id_and_status ON public.analyses USING btree (tenant_id, status);


--
-- Name: index_analyses_on_thread_ids; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_analyses_on_thread_ids ON public.analyses USING gin (((((steps -> 'thread'::text) -> 'result'::text) -> 'ids'::text)));


--
-- Name: index_analyses_parked; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_analyses_parked ON public.analyses USING btree (tenant_id, waits_on_id) WHERE ((status)::text = 'parked'::text);


--
-- Name: index_audit_events_on_analysis_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_audit_events_on_analysis_id ON public.audit_events USING btree (analysis_id);


--
-- Name: index_audit_events_on_feed_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_audit_events_on_feed_id ON public.audit_events USING btree (feed_id);


--
-- Name: index_audit_events_on_tenant_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_audit_events_on_tenant_id ON public.audit_events USING btree (tenant_id);


--
-- Name: index_audit_events_on_tenant_id_and_actor_and_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_audit_events_on_tenant_id_and_actor_and_id ON public.audit_events USING btree (tenant_id, actor, id);


--
-- Name: index_audit_events_on_tenant_id_and_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_audit_events_on_tenant_id_and_id ON public.audit_events USING btree (tenant_id, id);


--
-- Name: index_audit_events_on_tenant_id_and_status_and_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_audit_events_on_tenant_id_and_status_and_id ON public.audit_events USING btree (tenant_id, status, id);


--
-- Name: index_direct_uploads_on_resource_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_direct_uploads_on_resource_id ON public.direct_uploads USING btree (resource_id);


--
-- Name: index_direct_uploads_on_tenant_id_and_expires_at; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_direct_uploads_on_tenant_id_and_expires_at ON public.direct_uploads USING btree (tenant_id, expires_at);


--
-- Name: index_direct_uploads_on_token; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_direct_uploads_on_token ON public.direct_uploads USING btree (token);


--
-- Name: index_episode_moments_on_episode_id_and_at; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_episode_moments_on_episode_id_and_at ON public.episode_moments USING btree (episode_id, at);


--
-- Name: index_episode_moments_on_words; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_episode_moments_on_words ON public.episode_moments USING gin (to_tsvector('english'::regconfig, words));


--
-- Name: index_episodes_on_feed_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_episodes_on_feed_id ON public.episodes USING btree (feed_id);


--
-- Name: index_episodes_on_podcast_id_and_guid_digest; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_episodes_on_podcast_id_and_guid_digest ON public.episodes USING btree (podcast_id, guid_digest);


--
-- Name: index_episodes_on_podcast_id_and_published_at_and_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_episodes_on_podcast_id_and_published_at_and_id ON public.episodes USING btree (podcast_id, published_at, id);


--
-- Name: index_feed_edges_on_a_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_feed_edges_on_a_id ON public.feed_edges USING btree (a_id);


--
-- Name: index_feed_edges_on_b_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_feed_edges_on_b_id ON public.feed_edges USING btree (b_id);


--
-- Name: index_feed_edges_on_tenant_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_feed_edges_on_tenant_id ON public.feed_edges USING btree (tenant_id);


--
-- Name: index_feed_edges_on_tenant_id_and_a_id_and_b_id; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_feed_edges_on_tenant_id_and_a_id_and_b_id ON public.feed_edges USING btree (tenant_id, a_id, b_id);


--
-- Name: index_feed_edges_on_tenant_id_and_b_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_feed_edges_on_tenant_id_and_b_id ON public.feed_edges USING btree (tenant_id, b_id);


--
-- Name: index_feed_references_on_feed_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_feed_references_on_feed_id ON public.feed_references USING btree (feed_id);


--
-- Name: index_feed_references_on_locator; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_feed_references_on_locator ON public.feed_references USING btree (tenant_id, resource_id, locator_key) WHERE (locator_key IS NOT NULL);


--
-- Name: index_feed_references_on_resource_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_feed_references_on_resource_id ON public.feed_references USING btree (resource_id);


--
-- Name: index_feed_references_on_tenant_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_feed_references_on_tenant_id ON public.feed_references USING btree (tenant_id);


--
-- Name: index_feed_references_on_tenant_id_and_analyzed_at; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_feed_references_on_tenant_id_and_analyzed_at ON public.feed_references USING btree (tenant_id, analyzed_at);


--
-- Name: index_feed_references_on_tenant_id_and_digest; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_feed_references_on_tenant_id_and_digest ON public.feed_references USING btree (tenant_id, digest) WHERE (digest IS NOT NULL);


--
-- Name: index_feed_references_on_tenant_id_and_feed_id_and_role; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_feed_references_on_tenant_id_and_feed_id_and_role ON public.feed_references USING btree (tenant_id, feed_id, role);


--
-- Name: index_feed_references_on_tenant_id_and_mime; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_feed_references_on_tenant_id_and_mime ON public.feed_references USING btree (tenant_id, mime varchar_pattern_ops);


--
-- Name: index_feed_references_on_tenant_id_and_resource_id_and_seen_at; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_feed_references_on_tenant_id_and_resource_id_and_seen_at ON public.feed_references USING btree (tenant_id, resource_id, seen_at);


--
-- Name: index_feeds_awaiting_a_vector; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_feeds_awaiting_a_vector ON public.feeds USING btree (tenant_id, id) WHERE (embedded_at IS NULL);


--
-- Name: index_feeds_on_one_row_per_address; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_feeds_on_one_row_per_address ON public.feeds USING btree (tenant_id, type, key) WHERE ((type)::text = ANY (ARRAY[('xixo:tag'::character varying)::text, ('xixo:address'::character varying)::text, ('xixo:mime'::character varying)::text]));


--
-- Name: index_feeds_on_parent_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_feeds_on_parent_id ON public.feeds USING btree (parent_id);


--
-- Name: index_feeds_on_readers; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_feeds_on_readers ON public.feeds USING gin (readers);


--
-- Name: index_feeds_on_tenant_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_feeds_on_tenant_id ON public.feeds USING btree (tenant_id);


--
-- Name: index_feeds_on_tenant_id_and_created_at; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_feeds_on_tenant_id_and_created_at ON public.feeds USING btree (tenant_id, created_at);


--
-- Name: index_feeds_on_tenant_id_and_dated; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_feeds_on_tenant_id_and_dated ON public.feeds USING btree (tenant_id, COALESCE(sent_at, created_at), id);


--
-- Name: index_feeds_on_tenant_id_and_expires_at; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_feeds_on_tenant_id_and_expires_at ON public.feeds USING btree (tenant_id, expires_at) WHERE (expires_at IS NOT NULL);


--
-- Name: index_feeds_on_tenant_id_and_key; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_feeds_on_tenant_id_and_key ON public.feeds USING btree (tenant_id, key);


--
-- Name: index_feeds_on_tenant_id_and_origin; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_feeds_on_tenant_id_and_origin ON public.feeds USING btree (tenant_id, origin);


--
-- Name: index_feeds_on_tenant_id_and_parent_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_feeds_on_tenant_id_and_parent_id ON public.feeds USING btree (tenant_id, parent_id);


--
-- Name: index_feeds_on_tenant_id_and_sender; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_feeds_on_tenant_id_and_sender ON public.feeds USING btree (tenant_id, sender) WHERE (sender IS NOT NULL);


--
-- Name: index_feeds_on_tenant_id_and_session; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_feeds_on_tenant_id_and_session ON public.feeds USING btree (tenant_id, session) WHERE (session IS NOT NULL);


--
-- Name: index_feeds_on_tenant_id_and_space_id; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_feeds_on_tenant_id_and_space_id ON public.feeds USING btree (tenant_id, space_id) WHERE (space_id IS NOT NULL);


--
-- Name: index_feeds_on_tenant_id_and_type; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_feeds_on_tenant_id_and_type ON public.feeds USING btree (tenant_id, type);


--
-- Name: index_feeds_on_thread_ids; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_feeds_on_thread_ids ON public.feeds USING gin (thread_ids);


--
-- Name: index_founding_invites_on_digest; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_founding_invites_on_digest ON public.founding_invites USING btree (digest);


--
-- Name: index_gates_on_scope; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_gates_on_scope ON public.gates USING btree (tenant_id, key, reference_type, reference_id) NULLS NOT DISTINCT;


--
-- Name: index_gates_on_tenant_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_gates_on_tenant_id ON public.gates USING btree (tenant_id);


--
-- Name: index_link_chunks_on_link_exchange_id_and_seq; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_link_chunks_on_link_exchange_id_and_seq ON public.link_chunks USING btree (link_exchange_id, seq);


--
-- Name: index_link_chunks_on_tenant_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_link_chunks_on_tenant_id ON public.link_chunks USING btree (tenant_id);


--
-- Name: index_link_exchanges_on_parent_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_link_exchanges_on_parent_id ON public.link_exchanges USING btree (parent_id);


--
-- Name: index_link_exchanges_on_request; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_link_exchanges_on_request ON public.link_exchanges USING btree (request);


--
-- Name: index_link_exchanges_on_resource_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_link_exchanges_on_resource_id ON public.link_exchanges USING btree (resource_id);


--
-- Name: index_link_exchanges_on_tenant_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_link_exchanges_on_tenant_id ON public.link_exchanges USING btree (tenant_id);


--
-- Name: index_link_exchanges_on_tenant_id_and_created_at; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_link_exchanges_on_tenant_id_and_created_at ON public.link_exchanges USING btree (tenant_id, created_at);


--
-- Name: index_link_requests_on_device_digest; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_link_requests_on_device_digest ON public.link_requests USING btree (device_digest);


--
-- Name: index_link_requests_on_resource_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_link_requests_on_resource_id ON public.link_requests USING btree (resource_id);


--
-- Name: index_link_requests_on_tenant_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_link_requests_on_tenant_id ON public.link_requests USING btree (tenant_id);


--
-- Name: index_link_requests_on_tenant_id_and_expires_at; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_link_requests_on_tenant_id_and_expires_at ON public.link_requests USING btree (tenant_id, expires_at);


--
-- Name: index_link_requests_on_tenant_id_and_user_code; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_link_requests_on_tenant_id_and_user_code ON public.link_requests USING btree (tenant_id, user_code);


--
-- Name: index_link_rollouts_on_tenant_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_link_rollouts_on_tenant_id ON public.link_rollouts USING btree (tenant_id);


--
-- Name: index_link_rollouts_on_tenant_id_and_release; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_link_rollouts_on_tenant_id_and_release ON public.link_rollouts USING btree (tenant_id, release);


--
-- Name: index_link_rollouts_on_tenant_id_and_started_at; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_link_rollouts_on_tenant_id_and_started_at ON public.link_rollouts USING btree (tenant_id, started_at);


--
-- Name: index_listens_on_episode_id_and_subject; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_listens_on_episode_id_and_subject ON public.listens USING btree (episode_id, subject);


--
-- Name: index_listens_on_subject_and_updated_at; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_listens_on_subject_and_updated_at ON public.listens USING btree (subject, updated_at);


--
-- Name: index_measures_on_tenant_id_and_hour; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_measures_on_tenant_id_and_hour ON public.measures USING btree (tenant_id, hour);


--
-- Name: index_measures_on_tenant_id_and_name_and_label_and_hour; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_measures_on_tenant_id_and_name_and_label_and_hour ON public.measures USING btree (tenant_id, name, label, hour);


--
-- Name: index_moves_on_destination_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_moves_on_destination_id ON public.moves USING btree (destination_id);


--
-- Name: index_moves_on_feed_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_moves_on_feed_id ON public.moves USING btree (feed_id);


--
-- Name: index_moves_on_run_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_moves_on_run_id ON public.moves USING btree (run_id);


--
-- Name: index_moves_on_run_id_and_source_id_and_path; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_moves_on_run_id_and_source_id_and_path ON public.moves USING btree (run_id, source_id, path);


--
-- Name: index_moves_on_run_id_and_status; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_moves_on_run_id_and_status ON public.moves USING btree (run_id, status);


--
-- Name: index_moves_on_source_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_moves_on_source_id ON public.moves USING btree (source_id);


--
-- Name: index_moves_on_tenant_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_moves_on_tenant_id ON public.moves USING btree (tenant_id);


--
-- Name: index_passages_on_feed_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_passages_on_feed_id ON public.passages USING btree (feed_id);


--
-- Name: index_passages_on_tenant_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_passages_on_tenant_id ON public.passages USING btree (tenant_id);


--
-- Name: index_passages_on_tenant_id_and_embedded_at; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_passages_on_tenant_id_and_embedded_at ON public.passages USING btree (tenant_id, embedded_at);


--
-- Name: index_passages_on_tenant_id_and_feed_id_and_position; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_passages_on_tenant_id_and_feed_id_and_position ON public.passages USING btree (tenant_id, feed_id, "position");


--
-- Name: index_plays_on_episode_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_plays_on_episode_id ON public.plays USING btree (episode_id);


--
-- Name: index_plays_on_feed_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_plays_on_feed_id ON public.plays USING btree (feed_id);


--
-- Name: index_plays_on_tenant_id_and_started_at; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_plays_on_tenant_id_and_started_at ON public.plays USING btree (tenant_id, started_at);


--
-- Name: index_plays_on_tenant_id_and_subject_and_key; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_plays_on_tenant_id_and_subject_and_key ON public.plays USING btree (tenant_id, subject, key);


--
-- Name: index_plays_on_tenant_id_and_subject_and_started_at; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_plays_on_tenant_id_and_subject_and_started_at ON public.plays USING btree (tenant_id, subject, started_at);


--
-- Name: index_podcasts_on_next_check_at; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_podcasts_on_next_check_at ON public.podcasts USING btree (next_check_at) WHERE (followed_at IS NOT NULL);


--
-- Name: index_podcasts_on_tenant_id_and_url_digest; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_podcasts_on_tenant_id_and_url_digest ON public.podcasts USING btree (tenant_id, url_digest);


--
-- Name: index_problems_on_tenant_id_and_closed_at_and_last_at; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_problems_on_tenant_id_and_closed_at_and_last_at ON public.problems USING btree (tenant_id, closed_at, last_at);


--
-- Name: index_problems_on_tenant_id_and_signature; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_problems_on_tenant_id_and_signature ON public.problems USING btree (tenant_id, signature);


--
-- Name: index_proof_marks_on_expires_at; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_proof_marks_on_expires_at ON public.proof_marks USING btree (expires_at);


--
-- Name: index_proposals_on_analysis_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_proposals_on_analysis_id ON public.proposals USING btree (analysis_id);


--
-- Name: index_proposals_on_feed_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_proposals_on_feed_id ON public.proposals USING btree (feed_id);


--
-- Name: index_proposals_on_from_resource_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_proposals_on_from_resource_id ON public.proposals USING btree (from_resource_id);


--
-- Name: index_proposals_on_run_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_proposals_on_run_id ON public.proposals USING btree (run_id);


--
-- Name: index_proposals_on_space_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_proposals_on_space_id ON public.proposals USING btree (space_id);


--
-- Name: index_proposals_on_space_id_and_feed_id; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_proposals_on_space_id_and_feed_id ON public.proposals USING btree (space_id, feed_id) WHERE ((status)::text = 'proposed'::text);


--
-- Name: index_proposals_on_tenant_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_proposals_on_tenant_id ON public.proposals USING btree (tenant_id);


--
-- Name: index_proposals_on_tenant_id_and_space_id_and_status; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_proposals_on_tenant_id_and_space_id_and_status ON public.proposals USING btree (tenant_id, space_id, status);


--
-- Name: index_resource_blobs_on_resource_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_resource_blobs_on_resource_id ON public.resource_blobs USING btree (resource_id);


--
-- Name: index_resource_blobs_on_tenant_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_resource_blobs_on_tenant_id ON public.resource_blobs USING btree (tenant_id);


--
-- Name: index_resource_blobs_on_tenant_id_and_resource_id_and_key; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_resource_blobs_on_tenant_id_and_resource_id_and_key ON public.resource_blobs USING btree (tenant_id, resource_id, key);


--
-- Name: index_resources_on_id_and_tenant_id; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_resources_on_id_and_tenant_id ON public.resources USING btree (id, tenant_id);


--
-- Name: index_resources_on_one_default_inference_per_tenant; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_resources_on_one_default_inference_per_tenant ON public.resources USING btree (tenant_id) WHERE default_inference;


--
-- Name: index_resources_on_one_default_large_files_per_tenant; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_resources_on_one_default_large_files_per_tenant ON public.resources USING btree (tenant_id) WHERE default_large_files;


--
-- Name: index_resources_on_one_default_storage_per_tenant; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_resources_on_one_default_storage_per_tenant ON public.resources USING btree (tenant_id) WHERE default_storage;


--
-- Name: index_resources_on_serving; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_resources_on_serving ON public.resources USING gin (serving);


--
-- Name: index_resources_on_sync_due; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_resources_on_sync_due ON public.resources USING btree (tenant_id, next_sync_at) WHERE (sync_interval IS NOT NULL);


--
-- Name: index_resources_on_tenant_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_resources_on_tenant_id ON public.resources USING btree (tenant_id);


--
-- Name: index_resources_on_tenant_id_and_owner_subject; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_resources_on_tenant_id_and_owner_subject ON public.resources USING btree (tenant_id, owner_subject);


--
-- Name: index_resources_on_tenant_id_and_type_and_key; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_resources_on_tenant_id_and_type_and_key ON public.resources USING btree (tenant_id, type, key);


--
-- Name: index_resources_on_via; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_resources_on_via ON public.resources USING btree (tenant_id, via_id) WHERE (via_id IS NOT NULL);


--
-- Name: index_runs_on_resource_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_runs_on_resource_id ON public.runs USING btree (resource_id);


--
-- Name: index_runs_on_tenant_and_selector_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_runs_on_tenant_and_selector_id ON public.runs USING btree (tenant_id, ((selector ->> 'id'::text)));


--
-- Name: index_runs_on_tenant_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_runs_on_tenant_id ON public.runs USING btree (tenant_id);


--
-- Name: index_runs_on_tenant_id_and_kind_and_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_runs_on_tenant_id_and_kind_and_id ON public.runs USING btree (tenant_id, kind, id);


--
-- Name: index_runs_on_tenant_id_and_status_and_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_runs_on_tenant_id_and_status_and_id ON public.runs USING btree (tenant_id, status, id);


--
-- Name: index_schedules_on_feed_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_schedules_on_feed_id ON public.schedules USING btree (feed_id);


--
-- Name: index_schedules_on_tenant_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_schedules_on_tenant_id ON public.schedules USING btree (tenant_id);


--
-- Name: index_schedules_on_tenant_id_and_feed_id; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_schedules_on_tenant_id_and_feed_id ON public.schedules USING btree (tenant_id, feed_id);


--
-- Name: index_schedules_on_tenant_id_and_next_run_at; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_schedules_on_tenant_id_and_next_run_at ON public.schedules USING btree (tenant_id, next_run_at) WHERE ((next_run_at IS NOT NULL) AND (paused_at IS NULL));


--
-- Name: index_settings_on_scope; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_settings_on_scope ON public.settings USING btree (tenant_id, subject, key) NULLS NOT DISTINCT;


--
-- Name: index_settings_on_tenant_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_settings_on_tenant_id ON public.settings USING btree (tenant_id);


--
-- Name: index_tallies_on_tenant_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_tallies_on_tenant_id ON public.tallies USING btree (tenant_id);


--
-- Name: index_tallies_on_tenant_id_and_day_and_name; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_tallies_on_tenant_id_and_day_and_name ON public.tallies USING btree (tenant_id, day, name);


--
-- Name: index_tenants_on_subdomain; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_tenants_on_subdomain ON public.tenants USING btree (subdomain);


--
-- Name: index_todo_lists_on_tenant_id_and_title; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_todo_lists_on_tenant_id_and_title ON public.todo_lists USING btree (tenant_id, title);


--
-- Name: index_todos_on_feed_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_todos_on_feed_id ON public.todos USING btree (feed_id);


--
-- Name: index_todos_on_tenant_id_and_due_on; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_todos_on_tenant_id_and_due_on ON public.todos USING btree (tenant_id, due_on) WHERE (done_at IS NULL);


--
-- Name: index_todos_on_todo_list_id_and_done_at_and_position; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_todos_on_todo_list_id_and_done_at_and_position ON public.todos USING btree (todo_list_id, done_at, "position");


--
-- Name: index_tracks_on_feed_id; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_tracks_on_feed_id ON public.tracks USING btree (feed_id);


--
-- Name: index_tracks_on_tenant_id_and_album_key_and_disc_and_number; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_tracks_on_tenant_id_and_album_key_and_disc_and_number ON public.tracks USING btree (tenant_id, album_key, disc, number);


--
-- Name: index_update_checks_on_tenant_id_and_version; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_update_checks_on_tenant_id_and_version ON public.update_checks USING btree (tenant_id, version);


--
-- Name: index_video_details_on_tenant_id_and_key; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_video_details_on_tenant_id_and_key ON public.video_details USING btree (tenant_id, key);


--
-- Name: index_videos_on_feed_id; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_videos_on_feed_id ON public.videos USING btree (feed_id);


--
-- Name: index_videos_on_tenant_id_and_detail_key; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_videos_on_tenant_id_and_detail_key ON public.videos USING btree (tenant_id, detail_key);


--
-- Name: index_watches_on_feed_id_and_subject; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_watches_on_feed_id_and_subject ON public.watches USING btree (feed_id, subject);


--
-- Name: index_watches_on_tenant_id_and_subject_and_updated_at; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_watches_on_tenant_id_and_subject_and_updated_at ON public.watches USING btree (tenant_id, subject, updated_at);


--
-- Name: videos fk_rails_06bbebc98b; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.videos
    ADD CONSTRAINT fk_rails_06bbebc98b FOREIGN KEY (tenant_id) REFERENCES public.tenants(id);


--
-- Name: resource_blobs fk_rails_0740d6922f; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.resource_blobs
    ADD CONSTRAINT fk_rails_0740d6922f FOREIGN KEY (tenant_id) REFERENCES public.tenants(id);


--
-- Name: schedules fk_rails_084a346429; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.schedules
    ADD CONSTRAINT fk_rails_084a346429 FOREIGN KEY (tenant_id) REFERENCES public.tenants(id);


--
-- Name: proposals fk_rails_09d0b816bd; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.proposals
    ADD CONSTRAINT fk_rails_09d0b816bd FOREIGN KEY (analysis_id) REFERENCES public.analyses(id);


--
-- Name: runs fk_rails_0b416d37a1; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.runs
    ADD CONSTRAINT fk_rails_0b416d37a1 FOREIGN KEY (tenant_id) REFERENCES public.tenants(id);


--
-- Name: analyses fk_rails_0c7b97356e; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.analyses
    ADD CONSTRAINT fk_rails_0c7b97356e FOREIGN KEY (tenant_id) REFERENCES public.tenants(id);


--
-- Name: direct_uploads fk_rails_0d09f753f2; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.direct_uploads
    ADD CONSTRAINT fk_rails_0d09f753f2 FOREIGN KEY (resource_id) REFERENCES public.resources(id) ON DELETE CASCADE;


--
-- Name: todos fk_rails_0efe2c3433; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.todos
    ADD CONSTRAINT fk_rails_0efe2c3433 FOREIGN KEY (feed_id) REFERENCES public.feeds(id) ON DELETE SET NULL;


--
-- Name: plays fk_rails_10b749d69b; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.plays
    ADD CONSTRAINT fk_rails_10b749d69b FOREIGN KEY (tenant_id) REFERENCES public.tenants(id);


--
-- Name: gates fk_rails_1402937732; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.gates
    ADD CONSTRAINT fk_rails_1402937732 FOREIGN KEY (tenant_id) REFERENCES public.tenants(id);


--
-- Name: watches fk_rails_150640b86a; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.watches
    ADD CONSTRAINT fk_rails_150640b86a FOREIGN KEY (tenant_id) REFERENCES public.tenants(id);


--
-- Name: tallies fk_rails_16dc401ffc; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.tallies
    ADD CONSTRAINT fk_rails_16dc401ffc FOREIGN KEY (tenant_id) REFERENCES public.tenants(id);


--
-- Name: link_requests fk_rails_1775dc663c; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.link_requests
    ADD CONSTRAINT fk_rails_1775dc663c FOREIGN KEY (tenant_id) REFERENCES public.tenants(id);


--
-- Name: moves fk_rails_1c7a73379d; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.moves
    ADD CONSTRAINT fk_rails_1c7a73379d FOREIGN KEY (destination_id) REFERENCES public.resources(id) ON DELETE CASCADE;


--
-- Name: update_checks fk_rails_1c916a2fc6; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.update_checks
    ADD CONSTRAINT fk_rails_1c916a2fc6 FOREIGN KEY (tenant_id) REFERENCES public.tenants(id);


--
-- Name: moves fk_rails_21b2b37998; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.moves
    ADD CONSTRAINT fk_rails_21b2b37998 FOREIGN KEY (tenant_id) REFERENCES public.tenants(id);


--
-- Name: proposals fk_rails_2b58b18269; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.proposals
    ADD CONSTRAINT fk_rails_2b58b18269 FOREIGN KEY (from_resource_id) REFERENCES public.resources(id);


--
-- Name: episode_moments fk_rails_2db45d41e4; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.episode_moments
    ADD CONSTRAINT fk_rails_2db45d41e4 FOREIGN KEY (tenant_id) REFERENCES public.tenants(id);


--
-- Name: feed_references fk_rails_2dbee6c560; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.feed_references
    ADD CONSTRAINT fk_rails_2dbee6c560 FOREIGN KEY (resource_id) REFERENCES public.resources(id);


--
-- Name: link_chunks fk_rails_30685304ff; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.link_chunks
    ADD CONSTRAINT fk_rails_30685304ff FOREIGN KEY (tenant_id) REFERENCES public.tenants(id);


--
-- Name: link_exchanges fk_rails_36680d725f; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.link_exchanges
    ADD CONSTRAINT fk_rails_36680d725f FOREIGN KEY (tenant_id) REFERENCES public.tenants(id);


--
-- Name: audit_events fk_rails_36cb9d4698; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.audit_events
    ADD CONSTRAINT fk_rails_36cb9d4698 FOREIGN KEY (feed_id) REFERENCES public.feeds(id) ON DELETE SET NULL;


--
-- Name: settings fk_rails_3a7e6495d2; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.settings
    ADD CONSTRAINT fk_rails_3a7e6495d2 FOREIGN KEY (tenant_id) REFERENCES public.tenants(id);


--
-- Name: todos fk_rails_3e71219006; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.todos
    ADD CONSTRAINT fk_rails_3e71219006 FOREIGN KEY (todo_list_id) REFERENCES public.todo_lists(id) ON DELETE CASCADE;


--
-- Name: active_storage_attachments fk_rails_416c0e3daf; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.active_storage_attachments
    ADD CONSTRAINT fk_rails_416c0e3daf FOREIGN KEY (tenant_id) REFERENCES public.tenants(id);


--
-- Name: active_storage_variant_records fk_rails_44b5c7c4a1; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.active_storage_variant_records
    ADD CONSTRAINT fk_rails_44b5c7c4a1 FOREIGN KEY (tenant_id) REFERENCES public.tenants(id);


--
-- Name: todos fk_rails_52ad4f9198; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.todos
    ADD CONSTRAINT fk_rails_52ad4f9198 FOREIGN KEY (tenant_id) REFERENCES public.tenants(id);


--
-- Name: audit_events fk_rails_543bbbff97; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.audit_events
    ADD CONSTRAINT fk_rails_543bbbff97 FOREIGN KEY (analysis_id) REFERENCES public.analyses(id) ON DELETE SET NULL;


--
-- Name: moves fk_rails_59b5d3bf67; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.moves
    ADD CONSTRAINT fk_rails_59b5d3bf67 FOREIGN KEY (source_id) REFERENCES public.resources(id) ON DELETE CASCADE;


--
-- Name: tracks fk_rails_5a85dd4836; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.tracks
    ADD CONSTRAINT fk_rails_5a85dd4836 FOREIGN KEY (tenant_id) REFERENCES public.tenants(id);


--
-- Name: link_chunks fk_rails_5c2a9dea2f; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.link_chunks
    ADD CONSTRAINT fk_rails_5c2a9dea2f FOREIGN KEY (link_exchange_id) REFERENCES public.link_exchanges(id) ON DELETE CASCADE;


--
-- Name: proposals fk_rails_5ed4e05827; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.proposals
    ADD CONSTRAINT fk_rails_5ed4e05827 FOREIGN KEY (tenant_id) REFERENCES public.tenants(id);


--
-- Name: listens fk_rails_5f39333e59; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.listens
    ADD CONSTRAINT fk_rails_5f39333e59 FOREIGN KEY (tenant_id) REFERENCES public.tenants(id);


--
-- Name: feed_references fk_rails_610066d82a; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.feed_references
    ADD CONSTRAINT fk_rails_610066d82a FOREIGN KEY (feed_id) REFERENCES public.feeds(id);


--
-- Name: direct_uploads fk_rails_6a1b25d624; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.direct_uploads
    ADD CONSTRAINT fk_rails_6a1b25d624 FOREIGN KEY (tenant_id) REFERENCES public.tenants(id);


--
-- Name: passages fk_rails_6ffbde4107; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.passages
    ADD CONSTRAINT fk_rails_6ffbde4107 FOREIGN KEY (feed_id) REFERENCES public.feeds(id) ON DELETE CASCADE;


--
-- Name: proposals fk_rails_714799b9f3; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.proposals
    ADD CONSTRAINT fk_rails_714799b9f3 FOREIGN KEY (feed_id) REFERENCES public.feeds(id);


--
-- Name: active_storage_blobs fk_rails_717534d285; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.active_storage_blobs
    ADD CONSTRAINT fk_rails_717534d285 FOREIGN KEY (tenant_id) REFERENCES public.tenants(id);


--
-- Name: episodes fk_rails_77002f9ee3; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.episodes
    ADD CONSTRAINT fk_rails_77002f9ee3 FOREIGN KEY (podcast_id) REFERENCES public.podcasts(id) ON DELETE CASCADE;


--
-- Name: feeds fk_rails_7d054563df; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.feeds
    ADD CONSTRAINT fk_rails_7d054563df FOREIGN KEY (space_id) REFERENCES public.resources(id);


--
-- Name: plays fk_rails_7dba79963b; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.plays
    ADD CONSTRAINT fk_rails_7dba79963b FOREIGN KEY (episode_id) REFERENCES public.episodes(id) ON DELETE CASCADE;


--
-- Name: measures fk_rails_839741072c; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.measures
    ADD CONSTRAINT fk_rails_839741072c FOREIGN KEY (tenant_id) REFERENCES public.tenants(id);


--
-- Name: plays fk_rails_8a15772779; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.plays
    ADD CONSTRAINT fk_rails_8a15772779 FOREIGN KEY (feed_id) REFERENCES public.feeds(id) ON DELETE CASCADE;


--
-- Name: link_rollouts fk_rails_906eab746b; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.link_rollouts
    ADD CONSTRAINT fk_rails_906eab746b FOREIGN KEY (tenant_id) REFERENCES public.tenants(id);


--
-- Name: feed_edges fk_rails_90f851ca9c; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.feed_edges
    ADD CONSTRAINT fk_rails_90f851ca9c FOREIGN KEY (tenant_id) REFERENCES public.tenants(id);


--
-- Name: videos fk_rails_9125d2f0e5; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.videos
    ADD CONSTRAINT fk_rails_9125d2f0e5 FOREIGN KEY (feed_id) REFERENCES public.feeds(id) ON DELETE CASCADE;


--
-- Name: listens fk_rails_957a700e57; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.listens
    ADD CONSTRAINT fk_rails_957a700e57 FOREIGN KEY (episode_id) REFERENCES public.episodes(id) ON DELETE CASCADE;


--
-- Name: analyses fk_rails_966b3de0ba; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.analyses
    ADD CONSTRAINT fk_rails_966b3de0ba FOREIGN KEY (about_id) REFERENCES public.feeds(id) ON DELETE SET NULL;


--
-- Name: active_storage_variant_records fk_rails_993965df05; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.active_storage_variant_records
    ADD CONSTRAINT fk_rails_993965df05 FOREIGN KEY (blob_id) REFERENCES public.active_storage_blobs(id);


--
-- Name: todo_lists fk_rails_9c462be327; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.todo_lists
    ADD CONSTRAINT fk_rails_9c462be327 FOREIGN KEY (tenant_id) REFERENCES public.tenants(id);


--
-- Name: analyses fk_rails_9c589bf702; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.analyses
    ADD CONSTRAINT fk_rails_9c589bf702 FOREIGN KEY (reference_id) REFERENCES public.feed_references(id) ON DELETE SET NULL;


--
-- Name: link_requests fk_rails_9fcac51d5a; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.link_requests
    ADD CONSTRAINT fk_rails_9fcac51d5a FOREIGN KEY (resource_id) REFERENCES public.resources(id) ON DELETE SET NULL;


--
-- Name: episodes fk_rails_a1bcdee559; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.episodes
    ADD CONSTRAINT fk_rails_a1bcdee559 FOREIGN KEY (tenant_id) REFERENCES public.tenants(id);


--
-- Name: proposals fk_rails_a508d65f4d; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.proposals
    ADD CONSTRAINT fk_rails_a508d65f4d FOREIGN KEY (space_id) REFERENCES public.resources(id);


--
-- Name: episode_moments fk_rails_a50b08577a; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.episode_moments
    ADD CONSTRAINT fk_rails_a50b08577a FOREIGN KEY (episode_id) REFERENCES public.episodes(id) ON DELETE CASCADE;


--
-- Name: passages fk_rails_a77c30c7e1; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.passages
    ADD CONSTRAINT fk_rails_a77c30c7e1 FOREIGN KEY (tenant_id) REFERENCES public.tenants(id);


--
-- Name: feed_edges fk_rails_a9d258f3a7; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.feed_edges
    ADD CONSTRAINT fk_rails_a9d258f3a7 FOREIGN KEY (a_id) REFERENCES public.feeds(id);


--
-- Name: link_exchanges fk_rails_ad6467947f; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.link_exchanges
    ADD CONSTRAINT fk_rails_ad6467947f FOREIGN KEY (resource_id) REFERENCES public.resources(id) ON DELETE CASCADE;


--
-- Name: episodes fk_rails_af7d76070c; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.episodes
    ADD CONSTRAINT fk_rails_af7d76070c FOREIGN KEY (feed_id) REFERENCES public.feeds(id) ON DELETE SET NULL;


--
-- Name: tracks fk_rails_b495fb8f80; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.tracks
    ADD CONSTRAINT fk_rails_b495fb8f80 FOREIGN KEY (feed_id) REFERENCES public.feeds(id) ON DELETE CASCADE;


--
-- Name: video_details fk_rails_b5af389ed4; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.video_details
    ADD CONSTRAINT fk_rails_b5af389ed4 FOREIGN KEY (tenant_id) REFERENCES public.tenants(id);


--
-- Name: feeds fk_rails_be542f409b; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.feeds
    ADD CONSTRAINT fk_rails_be542f409b FOREIGN KEY (parent_id) REFERENCES public.feeds(id);


--
-- Name: watches fk_rails_c23461f3d9; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.watches
    ADD CONSTRAINT fk_rails_c23461f3d9 FOREIGN KEY (feed_id) REFERENCES public.feeds(id) ON DELETE CASCADE;


--
-- Name: active_storage_attachments fk_rails_c3b3935057; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.active_storage_attachments
    ADD CONSTRAINT fk_rails_c3b3935057 FOREIGN KEY (blob_id) REFERENCES public.active_storage_blobs(id);


--
-- Name: podcasts fk_rails_c62e1a80d7; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.podcasts
    ADD CONSTRAINT fk_rails_c62e1a80d7 FOREIGN KEY (tenant_id) REFERENCES public.tenants(id);


--
-- Name: feed_references fk_rails_c6d964abb8; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.feed_references
    ADD CONSTRAINT fk_rails_c6d964abb8 FOREIGN KEY (tenant_id) REFERENCES public.tenants(id);


--
-- Name: schedules fk_rails_ca53661ed7; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.schedules
    ADD CONSTRAINT fk_rails_ca53661ed7 FOREIGN KEY (feed_id) REFERENCES public.feeds(id);


--
-- Name: analyses fk_rails_cb98e2d7d6; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.analyses
    ADD CONSTRAINT fk_rails_cb98e2d7d6 FOREIGN KEY (waits_on_id) REFERENCES public.resources(id) ON DELETE SET NULL;


--
-- Name: analyses fk_rails_cca65eba28; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.analyses
    ADD CONSTRAINT fk_rails_cca65eba28 FOREIGN KEY (feed_id) REFERENCES public.feeds(id);


--
-- Name: resource_blobs fk_rails_cdd1132dc5; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.resource_blobs
    ADD CONSTRAINT fk_rails_cdd1132dc5 FOREIGN KEY (resource_id) REFERENCES public.resources(id);


--
-- Name: problems fk_rails_ce0d25da6f; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.problems
    ADD CONSTRAINT fk_rails_ce0d25da6f FOREIGN KEY (tenant_id) REFERENCES public.tenants(id);


--
-- Name: runs fk_rails_d4068a5e91; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.runs
    ADD CONSTRAINT fk_rails_d4068a5e91 FOREIGN KEY (resource_id) REFERENCES public.resources(id);


--
-- Name: feed_edges fk_rails_dba2ee0e5c; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.feed_edges
    ADD CONSTRAINT fk_rails_dba2ee0e5c FOREIGN KEY (b_id) REFERENCES public.feeds(id);


--
-- Name: resources fk_rails_dc32a866bd; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.resources
    ADD CONSTRAINT fk_rails_dc32a866bd FOREIGN KEY (tenant_id) REFERENCES public.tenants(id);


--
-- Name: moves fk_rails_e11e387771; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.moves
    ADD CONSTRAINT fk_rails_e11e387771 FOREIGN KEY (feed_id) REFERENCES public.feeds(id) ON DELETE SET NULL;


--
-- Name: feeds fk_rails_e5c16162e1; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.feeds
    ADD CONSTRAINT fk_rails_e5c16162e1 FOREIGN KEY (tenant_id) REFERENCES public.tenants(id);


--
-- Name: moves fk_rails_e741c8fd33; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.moves
    ADD CONSTRAINT fk_rails_e741c8fd33 FOREIGN KEY (run_id) REFERENCES public.runs(id) ON DELETE CASCADE;


--
-- Name: link_exchanges fk_rails_eaef297d35; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.link_exchanges
    ADD CONSTRAINT fk_rails_eaef297d35 FOREIGN KEY (parent_id) REFERENCES public.link_exchanges(id) ON DELETE CASCADE;


--
-- Name: proposals fk_rails_f38b81df3b; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.proposals
    ADD CONSTRAINT fk_rails_f38b81df3b FOREIGN KEY (run_id) REFERENCES public.runs(id);


--
-- Name: album_details fk_rails_fc16da24d9; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.album_details
    ADD CONSTRAINT fk_rails_fc16da24d9 FOREIGN KEY (tenant_id) REFERENCES public.tenants(id);


--
-- Name: audit_events fk_rails_fcd253d0d8; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.audit_events
    ADD CONSTRAINT fk_rails_fcd253d0d8 FOREIGN KEY (tenant_id) REFERENCES public.tenants(id);


--
-- Name: resources fk_resources_via; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.resources
    ADD CONSTRAINT fk_resources_via FOREIGN KEY (via_id, tenant_id) REFERENCES public.resources(id, tenant_id) ON DELETE RESTRICT;


--
-- Name: active_storage_attachments; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.active_storage_attachments ENABLE ROW LEVEL SECURITY;

--
-- Name: active_storage_blobs; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.active_storage_blobs ENABLE ROW LEVEL SECURITY;

--
-- Name: active_storage_variant_records; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.active_storage_variant_records ENABLE ROW LEVEL SECURITY;

--
-- Name: album_details; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.album_details ENABLE ROW LEVEL SECURITY;

--
-- Name: analyses; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.analyses ENABLE ROW LEVEL SECURITY;

--
-- Name: audit_events; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.audit_events ENABLE ROW LEVEL SECURITY;

--
-- Name: direct_uploads; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.direct_uploads ENABLE ROW LEVEL SECURITY;

--
-- Name: episode_moments; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.episode_moments ENABLE ROW LEVEL SECURITY;

--
-- Name: episodes; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.episodes ENABLE ROW LEVEL SECURITY;

--
-- Name: feed_edges; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.feed_edges ENABLE ROW LEVEL SECURITY;

--
-- Name: feed_references; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.feed_references ENABLE ROW LEVEL SECURITY;

--
-- Name: feeds; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.feeds ENABLE ROW LEVEL SECURITY;

--
-- Name: gates; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.gates ENABLE ROW LEVEL SECURITY;

--
-- Name: link_chunks; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.link_chunks ENABLE ROW LEVEL SECURITY;

--
-- Name: link_exchanges; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.link_exchanges ENABLE ROW LEVEL SECURITY;

--
-- Name: link_requests; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.link_requests ENABLE ROW LEVEL SECURITY;

--
-- Name: link_rollouts; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.link_rollouts ENABLE ROW LEVEL SECURITY;

--
-- Name: listens; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.listens ENABLE ROW LEVEL SECURITY;

--
-- Name: measures; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.measures ENABLE ROW LEVEL SECURITY;

--
-- Name: moves; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.moves ENABLE ROW LEVEL SECURITY;

--
-- Name: passages; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.passages ENABLE ROW LEVEL SECURITY;

--
-- Name: plays; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.plays ENABLE ROW LEVEL SECURITY;

--
-- Name: podcasts; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.podcasts ENABLE ROW LEVEL SECURITY;

--
-- Name: problems; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.problems ENABLE ROW LEVEL SECURITY;

--
-- Name: proposals; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.proposals ENABLE ROW LEVEL SECURITY;

--
-- Name: resource_blobs; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.resource_blobs ENABLE ROW LEVEL SECURITY;

--
-- Name: resources; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.resources ENABLE ROW LEVEL SECURITY;

--
-- Name: runs; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.runs ENABLE ROW LEVEL SECURITY;

--
-- Name: schedules; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.schedules ENABLE ROW LEVEL SECURITY;

--
-- Name: settings; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.settings ENABLE ROW LEVEL SECURITY;

--
-- Name: tallies; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.tallies ENABLE ROW LEVEL SECURITY;

--
-- Name: active_storage_attachments tenant_isolation; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY tenant_isolation ON public.active_storage_attachments USING ((tenant_id = (NULLIF(current_setting('xixo.tenant_id'::text, true), ''::text))::bigint)) WITH CHECK ((tenant_id = (NULLIF(current_setting('xixo.tenant_id'::text, true), ''::text))::bigint));


--
-- Name: active_storage_blobs tenant_isolation; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY tenant_isolation ON public.active_storage_blobs USING ((tenant_id = (NULLIF(current_setting('xixo.tenant_id'::text, true), ''::text))::bigint)) WITH CHECK ((tenant_id = (NULLIF(current_setting('xixo.tenant_id'::text, true), ''::text))::bigint));


--
-- Name: active_storage_variant_records tenant_isolation; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY tenant_isolation ON public.active_storage_variant_records USING ((tenant_id = (NULLIF(current_setting('xixo.tenant_id'::text, true), ''::text))::bigint)) WITH CHECK ((tenant_id = (NULLIF(current_setting('xixo.tenant_id'::text, true), ''::text))::bigint));


--
-- Name: album_details tenant_isolation; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY tenant_isolation ON public.album_details USING ((tenant_id = (NULLIF(current_setting('xixo.tenant_id'::text, true), ''::text))::bigint)) WITH CHECK ((tenant_id = (NULLIF(current_setting('xixo.tenant_id'::text, true), ''::text))::bigint));


--
-- Name: analyses tenant_isolation; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY tenant_isolation ON public.analyses USING ((tenant_id = (NULLIF(current_setting('xixo.tenant_id'::text, true), ''::text))::bigint)) WITH CHECK ((tenant_id = (NULLIF(current_setting('xixo.tenant_id'::text, true), ''::text))::bigint));


--
-- Name: audit_events tenant_isolation; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY tenant_isolation ON public.audit_events USING ((tenant_id = (NULLIF(current_setting('xixo.tenant_id'::text, true), ''::text))::bigint)) WITH CHECK ((tenant_id = (NULLIF(current_setting('xixo.tenant_id'::text, true), ''::text))::bigint));


--
-- Name: direct_uploads tenant_isolation; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY tenant_isolation ON public.direct_uploads USING ((tenant_id = (NULLIF(current_setting('xixo.tenant_id'::text, true), ''::text))::bigint)) WITH CHECK ((tenant_id = (NULLIF(current_setting('xixo.tenant_id'::text, true), ''::text))::bigint));


--
-- Name: episode_moments tenant_isolation; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY tenant_isolation ON public.episode_moments USING ((tenant_id = (NULLIF(current_setting('xixo.tenant_id'::text, true), ''::text))::bigint)) WITH CHECK ((tenant_id = (NULLIF(current_setting('xixo.tenant_id'::text, true), ''::text))::bigint));


--
-- Name: episodes tenant_isolation; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY tenant_isolation ON public.episodes USING ((tenant_id = (NULLIF(current_setting('xixo.tenant_id'::text, true), ''::text))::bigint)) WITH CHECK ((tenant_id = (NULLIF(current_setting('xixo.tenant_id'::text, true), ''::text))::bigint));


--
-- Name: feed_edges tenant_isolation; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY tenant_isolation ON public.feed_edges USING ((tenant_id = (NULLIF(current_setting('xixo.tenant_id'::text, true), ''::text))::bigint)) WITH CHECK ((tenant_id = (NULLIF(current_setting('xixo.tenant_id'::text, true), ''::text))::bigint));


--
-- Name: feed_references tenant_isolation; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY tenant_isolation ON public.feed_references USING ((tenant_id = (NULLIF(current_setting('xixo.tenant_id'::text, true), ''::text))::bigint)) WITH CHECK ((tenant_id = (NULLIF(current_setting('xixo.tenant_id'::text, true), ''::text))::bigint));


--
-- Name: feeds tenant_isolation; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY tenant_isolation ON public.feeds USING ((tenant_id = (NULLIF(current_setting('xixo.tenant_id'::text, true), ''::text))::bigint)) WITH CHECK ((tenant_id = (NULLIF(current_setting('xixo.tenant_id'::text, true), ''::text))::bigint));


--
-- Name: gates tenant_isolation; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY tenant_isolation ON public.gates USING ((tenant_id = (NULLIF(current_setting('xixo.tenant_id'::text, true), ''::text))::bigint)) WITH CHECK ((tenant_id = (NULLIF(current_setting('xixo.tenant_id'::text, true), ''::text))::bigint));


--
-- Name: link_chunks tenant_isolation; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY tenant_isolation ON public.link_chunks USING ((tenant_id = (NULLIF(current_setting('xixo.tenant_id'::text, true), ''::text))::bigint)) WITH CHECK ((tenant_id = (NULLIF(current_setting('xixo.tenant_id'::text, true), ''::text))::bigint));


--
-- Name: link_exchanges tenant_isolation; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY tenant_isolation ON public.link_exchanges USING ((tenant_id = (NULLIF(current_setting('xixo.tenant_id'::text, true), ''::text))::bigint)) WITH CHECK ((tenant_id = (NULLIF(current_setting('xixo.tenant_id'::text, true), ''::text))::bigint));


--
-- Name: link_requests tenant_isolation; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY tenant_isolation ON public.link_requests USING ((tenant_id = (NULLIF(current_setting('xixo.tenant_id'::text, true), ''::text))::bigint)) WITH CHECK ((tenant_id = (NULLIF(current_setting('xixo.tenant_id'::text, true), ''::text))::bigint));


--
-- Name: link_rollouts tenant_isolation; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY tenant_isolation ON public.link_rollouts USING ((tenant_id = (NULLIF(current_setting('xixo.tenant_id'::text, true), ''::text))::bigint)) WITH CHECK ((tenant_id = (NULLIF(current_setting('xixo.tenant_id'::text, true), ''::text))::bigint));


--
-- Name: listens tenant_isolation; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY tenant_isolation ON public.listens USING ((tenant_id = (NULLIF(current_setting('xixo.tenant_id'::text, true), ''::text))::bigint)) WITH CHECK ((tenant_id = (NULLIF(current_setting('xixo.tenant_id'::text, true), ''::text))::bigint));


--
-- Name: measures tenant_isolation; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY tenant_isolation ON public.measures USING ((tenant_id = (NULLIF(current_setting('xixo.tenant_id'::text, true), ''::text))::bigint)) WITH CHECK ((tenant_id = (NULLIF(current_setting('xixo.tenant_id'::text, true), ''::text))::bigint));


--
-- Name: moves tenant_isolation; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY tenant_isolation ON public.moves USING ((tenant_id = (NULLIF(current_setting('xixo.tenant_id'::text, true), ''::text))::bigint)) WITH CHECK ((tenant_id = (NULLIF(current_setting('xixo.tenant_id'::text, true), ''::text))::bigint));


--
-- Name: passages tenant_isolation; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY tenant_isolation ON public.passages USING ((tenant_id = (NULLIF(current_setting('xixo.tenant_id'::text, true), ''::text))::bigint)) WITH CHECK ((tenant_id = (NULLIF(current_setting('xixo.tenant_id'::text, true), ''::text))::bigint));


--
-- Name: plays tenant_isolation; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY tenant_isolation ON public.plays USING ((tenant_id = (NULLIF(current_setting('xixo.tenant_id'::text, true), ''::text))::bigint)) WITH CHECK ((tenant_id = (NULLIF(current_setting('xixo.tenant_id'::text, true), ''::text))::bigint));


--
-- Name: podcasts tenant_isolation; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY tenant_isolation ON public.podcasts USING ((tenant_id = (NULLIF(current_setting('xixo.tenant_id'::text, true), ''::text))::bigint)) WITH CHECK ((tenant_id = (NULLIF(current_setting('xixo.tenant_id'::text, true), ''::text))::bigint));


--
-- Name: problems tenant_isolation; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY tenant_isolation ON public.problems USING ((tenant_id = (NULLIF(current_setting('xixo.tenant_id'::text, true), ''::text))::bigint)) WITH CHECK ((tenant_id = (NULLIF(current_setting('xixo.tenant_id'::text, true), ''::text))::bigint));


--
-- Name: proposals tenant_isolation; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY tenant_isolation ON public.proposals USING ((tenant_id = (NULLIF(current_setting('xixo.tenant_id'::text, true), ''::text))::bigint)) WITH CHECK ((tenant_id = (NULLIF(current_setting('xixo.tenant_id'::text, true), ''::text))::bigint));


--
-- Name: resource_blobs tenant_isolation; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY tenant_isolation ON public.resource_blobs USING ((tenant_id = (NULLIF(current_setting('xixo.tenant_id'::text, true), ''::text))::bigint)) WITH CHECK ((tenant_id = (NULLIF(current_setting('xixo.tenant_id'::text, true), ''::text))::bigint));


--
-- Name: resources tenant_isolation; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY tenant_isolation ON public.resources USING ((tenant_id = (NULLIF(current_setting('xixo.tenant_id'::text, true), ''::text))::bigint)) WITH CHECK ((tenant_id = (NULLIF(current_setting('xixo.tenant_id'::text, true), ''::text))::bigint));


--
-- Name: runs tenant_isolation; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY tenant_isolation ON public.runs USING ((tenant_id = (NULLIF(current_setting('xixo.tenant_id'::text, true), ''::text))::bigint)) WITH CHECK ((tenant_id = (NULLIF(current_setting('xixo.tenant_id'::text, true), ''::text))::bigint));


--
-- Name: schedules tenant_isolation; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY tenant_isolation ON public.schedules USING ((tenant_id = (NULLIF(current_setting('xixo.tenant_id'::text, true), ''::text))::bigint)) WITH CHECK ((tenant_id = (NULLIF(current_setting('xixo.tenant_id'::text, true), ''::text))::bigint));


--
-- Name: settings tenant_isolation; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY tenant_isolation ON public.settings USING ((tenant_id = (NULLIF(current_setting('xixo.tenant_id'::text, true), ''::text))::bigint)) WITH CHECK ((tenant_id = (NULLIF(current_setting('xixo.tenant_id'::text, true), ''::text))::bigint));


--
-- Name: tallies tenant_isolation; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY tenant_isolation ON public.tallies USING ((tenant_id = (NULLIF(current_setting('xixo.tenant_id'::text, true), ''::text))::bigint)) WITH CHECK ((tenant_id = (NULLIF(current_setting('xixo.tenant_id'::text, true), ''::text))::bigint));


--
-- Name: todo_lists tenant_isolation; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY tenant_isolation ON public.todo_lists USING ((tenant_id = (NULLIF(current_setting('xixo.tenant_id'::text, true), ''::text))::bigint)) WITH CHECK ((tenant_id = (NULLIF(current_setting('xixo.tenant_id'::text, true), ''::text))::bigint));


--
-- Name: todos tenant_isolation; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY tenant_isolation ON public.todos USING ((tenant_id = (NULLIF(current_setting('xixo.tenant_id'::text, true), ''::text))::bigint)) WITH CHECK ((tenant_id = (NULLIF(current_setting('xixo.tenant_id'::text, true), ''::text))::bigint));


--
-- Name: tracks tenant_isolation; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY tenant_isolation ON public.tracks USING ((tenant_id = (NULLIF(current_setting('xixo.tenant_id'::text, true), ''::text))::bigint)) WITH CHECK ((tenant_id = (NULLIF(current_setting('xixo.tenant_id'::text, true), ''::text))::bigint));


--
-- Name: update_checks tenant_isolation; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY tenant_isolation ON public.update_checks USING ((tenant_id = (NULLIF(current_setting('xixo.tenant_id'::text, true), ''::text))::bigint)) WITH CHECK ((tenant_id = (NULLIF(current_setting('xixo.tenant_id'::text, true), ''::text))::bigint));


--
-- Name: video_details tenant_isolation; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY tenant_isolation ON public.video_details USING ((tenant_id = (NULLIF(current_setting('xixo.tenant_id'::text, true), ''::text))::bigint)) WITH CHECK ((tenant_id = (NULLIF(current_setting('xixo.tenant_id'::text, true), ''::text))::bigint));


--
-- Name: videos tenant_isolation; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY tenant_isolation ON public.videos USING ((tenant_id = (NULLIF(current_setting('xixo.tenant_id'::text, true), ''::text))::bigint)) WITH CHECK ((tenant_id = (NULLIF(current_setting('xixo.tenant_id'::text, true), ''::text))::bigint));


--
-- Name: watches tenant_isolation; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY tenant_isolation ON public.watches USING ((tenant_id = (NULLIF(current_setting('xixo.tenant_id'::text, true), ''::text))::bigint)) WITH CHECK ((tenant_id = (NULLIF(current_setting('xixo.tenant_id'::text, true), ''::text))::bigint));


--
-- Name: todo_lists; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.todo_lists ENABLE ROW LEVEL SECURITY;

--
-- Name: todos; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.todos ENABLE ROW LEVEL SECURITY;

--
-- Name: tracks; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.tracks ENABLE ROW LEVEL SECURITY;

--
-- Name: update_checks; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.update_checks ENABLE ROW LEVEL SECURITY;

--
-- Name: video_details; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.video_details ENABLE ROW LEVEL SECURITY;

--
-- Name: videos; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.videos ENABLE ROW LEVEL SECURITY;

--
-- Name: watches; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.watches ENABLE ROW LEVEL SECURITY;

--
-- PostgreSQL database dump complete
--

SET search_path TO "$user", public;

INSERT INTO "schema_migrations" (version) VALUES
('20270102110000'),
('20270102100000'),
('20270101120000'),
('20270101100000'),
('20261231250000'),
('20261231240000'),
('20261231230000'),
('20261231220000'),
('20261231210000'),
('20261231200000'),
('20261231190000'),
('20261231180000'),
('20261231170000'),
('20261221020000'),
('20261221010000'),
('20261220210000'),
('20261220190000'),
('20261220180000'),
('20261219231000'),
('20261219230000'),
('20261219200000'),
('20261219170000'),
('20261219010000'),
('20261218040000'),
('20261218030000'),
('20261218020000'),
('20261215040000'),
('20261214230000'),
('20261214160000'),
('20261214030000'),
('20261213220000'),
('20261207020000'),
('20261206160000'),
('20261206060000'),
('20261206050000'),
('20261206003000'),
('20261205230000'),
('20261205213000'),
('20261205210000'),
('20261201030000'),
('20261129170000'),
('20261031220000'),
('20261031190000'),
('20261020100000'),
('20261014120000'),
('20261014000000'),
('20261013200000'),
('20261013140000'),
('20261013010000'),
('20261012230000'),
('20261012210000'),
('20261012200000'),
('20261012190000'),
('20261012140000'),
('20261012030000'),
('20261011200000'),
('20261010230000'),
('20261010200000'),
('20261010160000'),
('20261003200000'),
('20260927070000'),
('20260927060000'),
('20260927050000'),
('20260927040000'),
('20260927030000'),
('20260927010000'),
('20260926210000'),
('20260926200000'),
('20260921230000'),
('20260914010000'),
('20260914000000'),
('20260913160000'),
('20260913150000'),
('20260913140000'),
('20260913130000'),
('20260913120000'),
('20260912200000');

