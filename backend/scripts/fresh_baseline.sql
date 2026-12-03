CREATE TABLE public.categorias (
    id BIGSERIAL NOT NULL,
    nombre VARCHAR(100) NOT NULL,
    descripcion TEXT,
    activo BOOLEAN DEFAULT 'true' NOT NULL,
    PRIMARY KEY (id),
    UNIQUE (nombre)
);

CREATE TABLE public.metodos_pago (
    id BIGSERIAL NOT NULL,
    codigo VARCHAR(30) NOT NULL,
    nombre VARCHAR(60) NOT NULL,
    activo BOOLEAN DEFAULT true NOT NULL,
    PRIMARY KEY (id),
    UNIQUE (codigo)
);

CREATE TABLE public.roles (
    id BIGINT PRIMARY KEY,
    nombre varchar(80) UNIQUE NOT NULL,
    descripcion text,
    activo boolean NOT NULL DEFAULT true
);

CREATE TABLE public.sucursales (
    id BIGINT GENERATED ALWAYS AS IDENTITY,
    nombre VARCHAR(100) NOT NULL,
    codigo VARCHAR(30) NOT NULL,
    direccion VARCHAR(255) NOT NULL,
    ciudad VARCHAR(100) NOT NULL,
    estado VARCHAR(100) NOT NULL,
    codigo_postal VARCHAR(10),
    telefono VARCHAR(20),
    latitud NUMERIC,
    longitud NUMERIC,
    activo BOOLEAN DEFAULT 'true' NOT NULL,
    created_at TIMESTAMP WITH TIME ZONE DEFAULT now() NOT NULL,
    updated_at TIMESTAMP WITH TIME ZONE DEFAULT now() NOT NULL,
    PRIMARY KEY (id),
    CONSTRAINT sucursales_latitud_check CHECK (latitud IS NULL OR (latitud >= -90 AND latitud <= 90)),
    CONSTRAINT sucursales_longitud_check CHECK (longitud IS NULL OR (longitud >= -180 AND longitud <= 180)),
    UNIQUE (codigo)
);

CREATE TABLE public.productos (
    id BIGINT GENERATED ALWAYS AS IDENTITY,
    categoria_id BIGINT NOT NULL,
    nombre VARCHAR(150) NOT NULL,
    descripcion TEXT,
    sku VARCHAR(50) NOT NULL,
    precio NUMERIC(12, 2) NOT NULL,
    imagen_url TEXT,
    activo BOOLEAN DEFAULT 'true' NOT NULL,
    created_at TIMESTAMP WITH TIME ZONE DEFAULT now() NOT NULL,
    updated_at TIMESTAMP WITH TIME ZONE DEFAULT now() NOT NULL,
    PRIMARY KEY (id),
    FOREIGN KEY(categoria_id) REFERENCES categorias (id),
    UNIQUE (sku)
);

CREATE INDEX idx_productos_categoria ON productos (categoria_id);

CREATE TABLE public.usuarios (
    id BIGINT GENERATED ALWAYS AS IDENTITY,
    rol_id BIGINT NOT NULL,
    nombre VARCHAR(100) NOT NULL,
    apellido VARCHAR(100) NOT NULL,
    email VARCHAR(254),
    password_hash TEXT,
    telefono VARCHAR(20),
    activo BOOLEAN DEFAULT true NOT NULL,
    created_at TIMESTAMP WITH TIME ZONE DEFAULT now() NOT NULL,
    updated_at TIMESTAMP WITH TIME ZONE DEFAULT now() NOT NULL,
    PRIMARY KEY (id),
    CONSTRAINT usuarios_rol_id_fkey FOREIGN KEY(rol_id) REFERENCES roles (id),
    UNIQUE (email)
);

CREATE TABLE public.clientes (
    id BIGINT GENERATED ALWAYS AS IDENTITY,
    usuario_id BIGINT,
    nombre VARCHAR(100) NOT NULL,
    apellido VARCHAR(100),
    email VARCHAR(254),
    telefono VARCHAR(20),
    fecha_nacimiento DATE,
    created_at TIMESTAMP WITH TIME ZONE DEFAULT now() NOT NULL,
    PRIMARY KEY (id),
    CONSTRAINT clientes_usuario_id_key UNIQUE (usuario_id),
    CONSTRAINT clientes_usuario_id_fkey FOREIGN KEY(usuario_id) REFERENCES usuarios (id)
);

CREATE TABLE public.empleados (
    id BIGINT GENERATED ALWAYS AS IDENTITY,
    usuario_id BIGINT NOT NULL,
    sucursal_id BIGINT NOT NULL,
    numero_empleado VARCHAR(30) NOT NULL,
    puesto VARCHAR(100) NOT NULL,
    created_at TIMESTAMP WITH TIME ZONE DEFAULT now() NOT NULL,
    PRIMARY KEY (id),
    UNIQUE (usuario_id),
    FOREIGN KEY(usuario_id) REFERENCES usuarios (id),
    FOREIGN KEY(sucursal_id) REFERENCES sucursales (id),
    UNIQUE (numero_empleado)
);

CREATE INDEX idx_empleados_sucursal ON empleados (sucursal_id);

CREATE TABLE public.inventarios (
    id BIGSERIAL NOT NULL,
    producto_id BIGINT NOT NULL,
    sucursal_id BIGINT NOT NULL,
    cantidad INTEGER DEFAULT '0' NOT NULL,
    stock_minimo INTEGER DEFAULT '0' NOT NULL,
    updated_at TIMESTAMP WITH TIME ZONE DEFAULT now() NOT NULL,
    PRIMARY KEY (id),
    CONSTRAINT inventarios_producto_id_sucursal_id_key UNIQUE (producto_id, sucursal_id),
    CONSTRAINT inventarios_cantidad_check CHECK (cantidad >= 0),
    CONSTRAINT inventarios_stock_minimo_check CHECK (stock_minimo >= 0),
    FOREIGN KEY(producto_id) REFERENCES productos (id),
    FOREIGN KEY(sucursal_id) REFERENCES sucursales (id)
);

CREATE TABLE public.producto_imagenes (
    id BIGINT GENERATED ALWAYS AS IDENTITY,
    producto_id BIGINT NOT NULL,
    url TEXT NOT NULL,
    es_principal BOOLEAN DEFAULT 'false' NOT NULL,
    orden INTEGER DEFAULT '0' NOT NULL,
    PRIMARY KEY (id),
    CONSTRAINT producto_imagenes_orden_check CHECK (orden >= 0),
    FOREIGN KEY(producto_id) REFERENCES productos (id)
);

CREATE TABLE public.movimientos_inventario (
    id BIGSERIAL NOT NULL,
    inventario_id BIGINT NOT NULL,
    tipo VARCHAR(20) NOT NULL,
    cantidad INTEGER NOT NULL,
    motivo VARCHAR(255),
    referencia_tipo VARCHAR(30),
    referencia_id BIGINT,
    usuario_id BIGINT,
    created_at TIMESTAMP WITH TIME ZONE DEFAULT now() NOT NULL,
    PRIMARY KEY (id),
    CONSTRAINT movimientos_inventario_cantidad_check CHECK (cantidad > 0),
    CONSTRAINT movimientos_inventario_tipo_check CHECK (tipo IN ('ENTRADA', 'SALIDA', 'VENTA', 'AJUSTE', 'TRASPASO')),
    FOREIGN KEY(inventario_id) REFERENCES inventarios (id),
    FOREIGN KEY(usuario_id) REFERENCES usuarios (id)
);

CREATE TABLE public.pedidos (
    id BIGINT GENERATED ALWAYS AS IDENTITY,
    numero_pedido VARCHAR(40) NOT NULL,
    cliente_id BIGINT NOT NULL,
    sucursal_id BIGINT NOT NULL,
    estado VARCHAR(20) DEFAULT 'PENDIENTE' NOT NULL,
    subtotal NUMERIC(12, 2) NOT NULL,
    descuento NUMERIC(12, 2) DEFAULT '0' NOT NULL,
    total NUMERIC(12, 2) NOT NULL,
    direccion_entrega TEXT,
    notas TEXT,
    fecha_pedido TIMESTAMP WITH TIME ZONE DEFAULT now() NOT NULL,
    created_at TIMESTAMP WITH TIME ZONE DEFAULT now() NOT NULL,
    updated_at TIMESTAMP WITH TIME ZONE DEFAULT now() NOT NULL,
    PRIMARY KEY (id),
    CONSTRAINT pedidos_numero_pedido_key UNIQUE (numero_pedido),
    CONSTRAINT pedidos_estado_check CHECK (estado IN ('PENDIENTE', 'CONFIRMADO', 'PREPARANDO', 'LISTO', 'ENTREGADO', 'CANCELADO')),
    CONSTRAINT pedidos_subtotal_check CHECK (subtotal >= 0),
    CONSTRAINT pedidos_descuento_check CHECK (descuento >= 0),
    CONSTRAINT pedidos_total_check CHECK (total >= 0),
    CONSTRAINT pedidos_cliente_id_fkey FOREIGN KEY(cliente_id) REFERENCES clientes (id),
    CONSTRAINT pedidos_sucursal_id_fkey FOREIGN KEY(sucursal_id) REFERENCES sucursales (id)
);

CREATE TABLE public.detalle_pedidos (
    id BIGINT GENERATED ALWAYS AS IDENTITY,
    pedido_id BIGINT NOT NULL,
    producto_id BIGINT NOT NULL,
    cantidad INTEGER NOT NULL,
    precio_unitario NUMERIC(12, 2) NOT NULL,
    descuento NUMERIC(12, 2) DEFAULT '0' NOT NULL,
    subtotal NUMERIC(12, 2) NOT NULL,
    PRIMARY KEY (id),
    CONSTRAINT detalle_pedidos_cantidad_check CHECK (cantidad > 0),
    CONSTRAINT detalle_pedidos_precio_unitario_check CHECK (precio_unitario >= 0),
    CONSTRAINT detalle_pedidos_descuento_check CHECK (descuento >= 0),
    CONSTRAINT detalle_pedidos_subtotal_check CHECK (subtotal >= 0),
    CONSTRAINT detalle_pedidos_pedido_id_fkey FOREIGN KEY(pedido_id) REFERENCES pedidos (id),
    CONSTRAINT detalle_pedidos_producto_id_fkey FOREIGN KEY(producto_id) REFERENCES productos (id)
);

CREATE TABLE public.ventas (
    id BIGSERIAL NOT NULL,
    numero_venta VARCHAR(40) NOT NULL,
    cliente_id BIGINT,
    empleado_id BIGINT,
    sucursal_id BIGINT NOT NULL,
    pedido_id BIGINT,
    tipo VARCHAR(10) NOT NULL,
    estado VARCHAR(20) DEFAULT 'PENDIENTE' NOT NULL,
    subtotal NUMERIC(12, 2) NOT NULL,
    descuento NUMERIC(12, 2) DEFAULT '0' NOT NULL,
    total NUMERIC(12, 2) NOT NULL,
    fecha TIMESTAMP WITH TIME ZONE DEFAULT now() NOT NULL,
    created_at TIMESTAMP WITH TIME ZONE DEFAULT now() NOT NULL,
    PRIMARY KEY (id),
    CONSTRAINT ventas_tipo_check CHECK (tipo IN ('FISICA','EN_LINEA')),
    CONSTRAINT ventas_estado_check CHECK (estado IN ('PENDIENTE','CONFIRMADA','CANCELADA')),
    CONSTRAINT ventas_importes_check CHECK (subtotal >= 0 AND descuento >= 0 AND total >= 0),
    CONSTRAINT ventas_empleado_check CHECK (tipo <> 'FISICA' OR empleado_id IS NOT NULL),
    CONSTRAINT ventas_cliente_check CHECK (tipo <> 'EN_LINEA' OR cliente_id IS NOT NULL),
    UNIQUE (numero_venta),
    FOREIGN KEY(cliente_id) REFERENCES clientes (id),
    FOREIGN KEY(empleado_id) REFERENCES empleados (id),
    FOREIGN KEY(sucursal_id) REFERENCES sucursales (id),
    UNIQUE (pedido_id),
    FOREIGN KEY(pedido_id) REFERENCES pedidos (id)
);

CREATE TABLE public.detalle_ventas (
    id BIGSERIAL NOT NULL,
    venta_id BIGINT NOT NULL,
    producto_id BIGINT NOT NULL,
    cantidad INTEGER NOT NULL,
    precio_unitario NUMERIC(12, 2) NOT NULL,
    descuento NUMERIC(12, 2) DEFAULT '0' NOT NULL,
    subtotal NUMERIC(12, 2) NOT NULL,
    PRIMARY KEY (id),
    CONSTRAINT detalle_venta_importes_check CHECK (cantidad > 0 AND precio_unitario >= 0 AND descuento >= 0 AND subtotal >= 0),
    FOREIGN KEY(venta_id) REFERENCES ventas (id),
    FOREIGN KEY(producto_id) REFERENCES productos (id)
);

CREATE TABLE public.facturas (
    id BIGSERIAL NOT NULL,
    venta_id BIGINT NOT NULL,
    cliente_id BIGINT NOT NULL,
    rfc VARCHAR(13) NOT NULL,
    razon_social VARCHAR(255) NOT NULL,
    uso_cfdi VARCHAR(10),
    uuid UUID,
    proveedor VARCHAR(100),
    referencia_proveedor VARCHAR(255),
    estado VARCHAR(20) DEFAULT 'PENDIENTE' NOT NULL,
    fecha_emision TIMESTAMP WITH TIME ZONE,
    created_at TIMESTAMP WITH TIME ZONE DEFAULT now() NOT NULL,
    updated_at TIMESTAMP WITH TIME ZONE DEFAULT now() NOT NULL,
    PRIMARY KEY (id),
    CONSTRAINT facturas_estado_check CHECK (estado IN ('PENDIENTE','EMITIDA','CANCELADA')),
    UNIQUE (venta_id),
    FOREIGN KEY(venta_id) REFERENCES ventas (id),
    FOREIGN KEY(cliente_id) REFERENCES clientes (id),
    UNIQUE (uuid)
);

CREATE TABLE public.pagos (
    id BIGSERIAL NOT NULL,
    venta_id BIGINT NOT NULL,
    metodo_pago_id BIGINT NOT NULL,
    proveedor VARCHAR(30) DEFAULT 'INTERNO' NOT NULL,
    monto NUMERIC(12, 2) NOT NULL,
    moneda VARCHAR(3) DEFAULT 'MXN' NOT NULL,
    estado VARCHAR(20) DEFAULT 'PENDIENTE' NOT NULL,
    referencia VARCHAR(255),
    proveedor_payment_id VARCHAR(255),
    fecha_vencimiento TIMESTAMP WITH TIME ZONE,
    paid_at TIMESTAMP WITH TIME ZONE,
    created_at TIMESTAMP WITH TIME ZONE DEFAULT now() NOT NULL,
    updated_at TIMESTAMP WITH TIME ZONE DEFAULT now() NOT NULL,
    PRIMARY KEY (id),
    CONSTRAINT pagos_monto_check CHECK (monto > 0),
    CONSTRAINT pagos_proveedor_check CHECK (proveedor IN ('INTERNO','STRIPE','OTRO')),
    CONSTRAINT pagos_estado_check CHECK (estado IN ('PENDIENTE','EN_PROCESO','APROBADO','RECHAZADO','VENCIDO','REEMBOLSADO','CANCELADO')),
    FOREIGN KEY(venta_id) REFERENCES ventas (id),
    FOREIGN KEY(metodo_pago_id) REFERENCES metodos_pago (id)
);

CREATE TABLE public.tickets (
    id BIGSERIAL NOT NULL,
    venta_id BIGINT NOT NULL,
    numero_ticket VARCHAR(50) NOT NULL,
    fecha_emision TIMESTAMP WITH TIME ZONE DEFAULT now() NOT NULL,
    PRIMARY KEY (id),
    UNIQUE (venta_id),
    FOREIGN KEY(venta_id) REFERENCES ventas (id),
    UNIQUE (numero_ticket)
);

INSERT INTO public.roles (id,nombre) VALUES (1,'Administrador'),(2,'Empleado'),(3,'Cliente');

CREATE UNIQUE INDEX uq_pagos_proveedor_externo ON public.pagos(proveedor,proveedor_payment_id) WHERE proveedor_payment_id IS NOT NULL;
