CREATE TABLE customers (
    id SERIAL PRIMARY KEY,
    name VARCHAR(100) NOT NULL,
    credit_limit NUMERIC DEFAULT 0 -- Giới hạn tín dụng tối đa
);

CREATE TABLE orders (
    id SERIAL PRIMARY KEY,
    customer_id INT REFERENCES customers(id) NOT NULL,
    order_amount NUMERIC NOT NULL,
    created_at TIMESTAMP WITHOUT TIME ZONE DEFAULT NOW()
);


-- 2. Viết Function check_credit_limit()
CREATE OR REPLACE FUNCTION check_credit_limit()
RETURNS TRIGGER AS $$
DECLARE
    v_current_total_orders NUMERIC; -- Tổng giá trị đơn hàng hiện tại của khách
    v_credit_limit NUMERIC;          -- Giới hạn tín dụng của khách
BEGIN
    -- 1. Lấy giới hạn tín dụng của khách hàng
    SELECT credit_limit
    INTO v_credit_limit
    FROM customers
    WHERE id = NEW.customer_id; -- NEW.customer_id là ID của khách hàng trong đơn hàng mới
    
    -- Kiểm tra nếu không tìm thấy khách hàng
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Lỗi: Khách hàng có ID % không tồn tại.', NEW.customer_id;
    END IF;

    -- 2. Tính tổng giá trị đơn hàng HIỆN TẠI (trước khi thêm đơn hàng mới)
    SELECT COALESCE(SUM(order_amount), 0) -- COALESCE để đảm bảo kết quả không phải NULL
    INTO v_current_total_orders
    FROM orders
    WHERE customer_id = NEW.customer_id;

    -- 3. Kiểm tra tổng giá trị đơn hàng SAU KHI INSERT (Tổng hiện tại + Đơn hàng mới)
    IF v_current_total_orders + NEW.order_amount > v_credit_limit THEN
        -- Nếu vượt hạn mức, HỦY bỏ lệnh INSERT bằng cách RAISE EXCEPTION
        RAISE EXCEPTION 'Lỗi giao dịch: Tổng đơn hàng hiện tại (%.2f) + Đơn hàng mới (%.2f) vượt quá Hạn mức Tín dụng (%.2f) của Khách hàng ID %.',
                        v_current_total_orders, NEW.order_amount, v_credit_limit, NEW.customer_id;
    END IF;

    -- Nếu hợp lệ, trả về NEW để quá trình INSERT tiếp tục
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

-- 3. Tạo Trigger trg_check_credit_credit
-- Gán Trigger này để gọi Function check_credit_limit() trước khi thực hiện INSERT
CREATE OR REPLACE TRIGGER trg_check_credit_credit
BEFORE INSERT ON orders
FOR EACH ROW
EXECUTE FUNCTION check_credit_limit();


-- Yêu cầu 2: Thực hành chèn dữ liệu và thử các trường hợp khác nhau
--------------------------------------------------------------------------------

-- THỰC HÀNH: Chèn dữ liệu mẫu vào customers
RAISE NOTICE '--- BƯỚC 1: CHÈN DỮ LIỆU KHÁCH HÀNG ---';
INSERT INTO customers (name, credit_limit) VALUES
('Nguyễn A', 1000.00), -- Khách hàng A: Hạn mức 1000
('Trần B', 500.00);    -- Khách hàng B: Hạn mức 500

-- Xem dữ liệu khách hàng
SELECT * FROM customers;


-- THỰC HÀNH: Trường hợp HỢP LỆ (Khách hàng A)
RAISE NOTICE '--- TRƯỜNG HỢP 1: HỢP LỆ (KH A) ---';
-- Đơn hàng 1 (A): 300 (Tổng: 300/1000)
INSERT INTO orders (customer_id, order_amount) VALUES (1, 300.00);
-- Đơn hàng 2 (A): 400 (Tổng: 700/1000)
INSERT INTO orders (customer_id, order_amount) VALUES (1, 400.00);

-- Kiểm tra dữ liệu orders (ID 1 sẽ có 2 đơn hàng)
SELECT * FROM orders WHERE customer_id = 1;


-- THỰC HÀNH: Trường hợp VƯỢT HẠN MỨC (Khách hàng A)
RAISE NOTICE '--- TRƯỜNG HỢP 2: VƯỢT HẠN MỨC (KH A) ---';
-- Tổng hiện tại của A là 700. Nếu thêm đơn hàng 350, tổng sẽ là 1050 > 1000
DO $$
BEGIN
    RAISE NOTICE 'Thử INSERT đơn hàng 350.00 cho KH ID 1...';
    INSERT INTO orders (customer_id, order_amount) VALUES (1, 350.00);
EXCEPTION
    WHEN OTHERS THEN
        RAISE NOTICE 'EXCEPTION BỊ BẮT: %', SQLERRM;
        RAISE NOTICE 'Kiểm tra: Đơn hàng này KHÔNG được phép thêm vào bảng ORDERS.';
END $$;


-- THỰC HÀNH: Trường hợp HỢP LỆ (Khách hàng B)
RAISE NOTICE '--- TRƯỜNG HỢP 3: HỢP LỆ (KH B) ---';
-- Đơn hàng 1 (B): 500 (Tổng: 500/500 - Vừa đủ)
INSERT INTO orders (customer_id, order_amount) VALUES (2, 500.00);

-- Kiểm tra dữ liệu orders (ID 2 sẽ có 1 đơn hàng)
SELECT * FROM orders WHERE customer_id = 2;


-- THỰC HÀNH: Trường hợp VƯỢT HẠN MỨC NGAY LẬP TỨC (Khách hàng B)
RAISE NOTICE '--- TRƯỜNG HỢP 4: VƯỢT HẠN MỨC NGAY LẬP TỨC (KH B) ---';
-- Tổng hiện tại của B là 500. Nếu thêm đơn hàng 1, tổng sẽ là 501 > 500
DO $$
BEGIN
    RAISE NOTICE 'Thử INSERT đơn hàng 1.00 cho KH ID 2...';
    INSERT INTO orders (customer_id, order_amount) VALUES (2, 1.00);
EXCEPTION
    WHEN OTHERS THEN
        RAISE NOTICE 'EXCEPTION BỊ BẮT: %', SQLERRM;
        RAISE NOTICE 'Kiểm tra: Đơn hàng này KHÔNG được phép thêm vào bảng ORDERS.';
END $$;